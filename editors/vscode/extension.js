"use strict";

const vscode = require("vscode");
const { spawn } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const RELEASES_URL = "https://github.com/SinghGurjot01-Code/AVON/releases/latest";

let client = null;
let diagCollection = null;
let avonTerminal = null;

function isOnPath(binName) {
  const pathEnv = process.env.PATH || "";
  for (const dir of pathEnv.split(path.delimiter)) {
    if (!dir) continue;
    const cand = path.join(dir, binName);
    if (fs.existsSync(cand)) return true;
  }
  return false;
}

function getCommandBinaryDisplay(binPath) {
  const cfg = vscode.workspace.getConfiguration("avon");
  const configured = (cfg.get("serverPath") || "").trim();
  if (configured && fs.existsSync(configured)) return configured;

  const binName = process.platform === "win32" ? "av.exe" : "av";
  if (isOnPath(binName)) return "av";
  return binPath;
}

function detectShellKind(terminal) {
  const shellPath = (
    (terminal && terminal.creationOptions && terminal.creationOptions.shellPath) ||
    vscode.env.shell ||
    ""
  ).toLowerCase();
  if (shellPath.includes("cmd.exe") || shellPath.endsWith("\\cmd") || shellPath === "cmd") {
    return "cmd";
  }
  if (shellPath.includes("powershell") || shellPath.includes("pwsh")) {
    return "powershell";
  }
  if (process.platform === "win32" && !shellPath.includes("bash") && !shellPath.includes("zsh") && !shellPath.includes("sh")) {
    return "powershell";
  }
  return "posix";
}

function quoteArg(arg, shellKind) {
  if (!/[\s"'$`&|;<>()^]/.test(arg)) return arg;
  if (shellKind === "powershell") {
    return `'${arg.replace(/'/g, "''")}'`;
  }
  if (shellKind === "cmd") {
    return `"${arg.replace(/"/g, '""')}"`;
  }
  return `'${arg.replace(/'/g, "'\\''")}'`;
}

function formatCommand(binDisplay, args, shellKind) {
  const quotedBin = quoteArg(binDisplay, shellKind);
  const exe = shellKind === "powershell" && quotedBin !== binDisplay ? `& ${quotedBin}` : quotedBin;
  return [exe, ...args.map((a) => quoteArg(a, shellKind))].join(" ");
}

function getOrCreateTerminal(cwd) {
  if (!avonTerminal) {
    avonTerminal = vscode.window.createTerminal({ name: "AVON", cwd });
  }
  return avonTerminal;
}

function resolveServerBinary() {
  const cfg = vscode.workspace.getConfiguration("avon");
  const configured = (cfg.get("serverPath") || "").trim();
  if (configured && fs.existsSync(configured)) {
    return configured;
  }

  const binName = process.platform === "win32" ? "av.exe" : "av";
  const pathEnv = process.env.PATH || "";
  for (const dir of pathEnv.split(path.delimiter)) {
    if (!dir) continue;
    const cand = path.join(dir, binName);
    if (fs.existsSync(cand)) return cand;
  }

  const fallbacks = process.platform === "win32"
    ? [
        process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, "Programs", "AVON", "bin", "av.exe")
      ]
    : [
        path.join(os.homedir(), ".local", "avon", "bin", "av"),
        path.join(os.homedir(), ".local", "bin", "av"),
        "/usr/local/bin/av",
        "/usr/bin/av"
      ];

  for (const cand of fallbacks) {
    if (cand && fs.existsSync(cand)) return cand;
  }
  return null;
}

async function requireCompilerBinary() {
  const binPath = resolveServerBinary();
  if (binPath) return binPath;

  const choice = await vscode.window.showErrorMessage(
    "AVON compiler (av / av.exe) not found on PATH. Install AVON or set 'avon.serverPath'.",
    "Download AVON",
    "Open Settings"
  );
  if (choice === "Download AVON") {
    vscode.env.openExternal(vscode.Uri.parse(RELEASES_URL));
  } else if (choice === "Open Settings") {
    vscode.commands.executeCommand("workbench.action.openSettings", "avon.serverPath");
  }
  return null;
}

function getTargetUri(uri) {
  if (uri && uri.fsPath) return uri;
  const editor = vscode.window.activeTextEditor;
  if (editor && editor.document && editor.document.uri) {
    return editor.document.uri;
  }
  return null;
}

function findProjectRoot(startDir) {
  let dir = startDir;
  while (dir) {
    if (fs.existsSync(path.join(dir, "av.toml"))) {
      return dir;
    }
    const parent = path.dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
  return null;
}

async function saveIfNeeded(uri) {
  const cfg = vscode.workspace.getConfiguration("avon");
  if (!cfg.get("saveBeforeRun", true)) return;

  for (const doc of vscode.workspace.textDocuments) {
    if (!doc.isDirty) continue;
    if ((uri && doc.uri.toString() === uri.toString()) || (!uri && doc.languageId === "avon")) {
      await doc.save();
    }
  }
}

async function runAvonCommand(args, cwd) {
  const binPath = await requireCompilerBinary();
  if (!binPath) return;

  const terminal = getOrCreateTerminal(cwd);
  const shellKind = detectShellKind(terminal);
  const binDisplay = getCommandBinaryDisplay(binPath);

  const termCwd = (terminal.creationOptions && terminal.creationOptions.cwd) || cwd;
  const displayArgs = args.map((arg) => {
    if (arg && typeof arg === "string" && path.isAbsolute(arg) && termCwd) {
      const rel = path.relative(termCwd, arg);
      if (rel && !rel.startsWith("..") && !path.isAbsolute(rel)) {
        return rel;
      }
    }
    return arg;
  });

  const cmd = formatCommand(binDisplay, displayArgs, shellKind);
  terminal.show(true);
  terminal.sendText(cmd, true);
}

class AvonLspClient {
  constructor(binPath, diags) {
    this.binPath = binPath;
    this.diags = diags;
    this.proc = null;
    this.nextId = 1;
    this.pending = new Map();
    this.buf = Buffer.alloc(0);
    this.ready = false;
  }

  start() {
    this.proc = spawn(this.binPath, ["lsp"], {
      stdio: ["pipe", "pipe", "pipe"]
    });

    this.proc.stdout.on("data", (chunk) => this._onData(chunk));
    this.proc.on("exit", () => {
      this.ready = false;
      for (const [, p] of this.pending) {
        p.resolve(null);
      }
      this.pending.clear();
    });

    const rootUri = vscode.workspace.workspaceFolders && vscode.workspace.workspaceFolders.length > 0
      ? vscode.workspace.workspaceFolders[0].uri.toString()
      : null;

    this.sendRequest("initialize", {
      processId: process.pid,
      rootUri,
      capabilities: {}
    }).then(() => {
      this.ready = true;
      this.sendNotification("initialized", {});
      for (const doc of vscode.workspace.textDocuments) {
        if (doc.languageId === "avon") {
          this.didOpen(doc);
        }
      }
    });
  }

  stop() {
    if (!this.proc) return;
    const proc = this.proc;
    this.proc = null;
    this.ready = false;
    try {
      this.sendRequest("shutdown", null).finally(() => {
        try {
          this.sendNotification("exit", null);
        } catch (_) {
          // ignore shutdown race
        }
        try {
          proc.kill();
        } catch (_) {
          // ignore already exited
        }
      });
    } catch (_) {
      try {
        proc.kill();
      } catch (_) {
        // ignore already exited
      }
    }
  }

  _write(obj) {
    if (!this.proc || !this.proc.stdin.writable) return;
    const body = Buffer.from(JSON.stringify(obj), "utf8");
    const hdr = Buffer.from(`Content-Length: ${body.length}\r\n\r\n`, "ascii");
    this.proc.stdin.write(Buffer.concat([hdr, body]));
  }

  sendRequest(method, params) {
    const id = this.nextId++;
    return new Promise((resolve) => {
      this.pending.set(id, { resolve });
      this._write({ jsonrpc: "2.0", id, method, params });
    });
  }

  sendNotification(method, params) {
    this._write({ jsonrpc: "2.0", method, params });
  }

  didOpen(doc) {
    this.sendNotification("textDocument/didOpen", {
      textDocument: {
        uri: doc.uri.toString(),
        languageId: "avon",
        version: doc.version,
        text: doc.getText()
      }
    });
  }

  didChange(doc) {
    this.sendNotification("textDocument/didChange", {
      textDocument: {
        uri: doc.uri.toString(),
        version: doc.version
      },
      contentChanges: [{ text: doc.getText() }]
    });
  }

  didSave(doc) {
    this.sendNotification("textDocument/didSave", {
      textDocument: { uri: doc.uri.toString() },
      text: doc.getText()
    });
  }

  didClose(doc) {
    this.sendNotification("textDocument/didClose", {
      textDocument: { uri: doc.uri.toString() }
    });
  }

  _onData(chunk) {
    this.buf = Buffer.concat([this.buf, chunk]);
    while (true) {
      const sep = this.buf.indexOf("\r\n\r\n");
      if (sep < 0) return;
      const hdrText = this.buf.slice(0, sep).toString("ascii");
      const m = /Content-Length:\s*(\d+)/i.exec(hdrText);
      if (!m) {
        this.buf = this.buf.slice(sep + 4);
        continue;
      }
      const len = parseInt(m[1], 10);
      const total = sep + 4 + len;
      if (this.buf.length < total) return;
      const bodyStr = this.buf.slice(sep + 4, total).toString("utf8");
      this.buf = this.buf.slice(total);
      try {
        this._handleMessage(JSON.parse(bodyStr));
      } catch (_) {
        // ignore malformed frame
      }
    }
  }

  _handleMessage(msg) {
    if (typeof msg.id === "number" && this.pending.has(msg.id)) {
      const p = this.pending.get(msg.id);
      this.pending.delete(msg.id);
      p.resolve(msg.result);
      return;
    }
    if (msg.method === "textDocument/publishDiagnostics" && msg.params) {
      const uri = vscode.Uri.parse(msg.params.uri);
      const list = (msg.params.diagnostics || []).map((d) => {
        const range = new vscode.Range(
          d.range.start.line,
          d.range.start.character,
          d.range.end.line,
          d.range.end.character
        );
        const sev = d.severity === 2 ? vscode.DiagnosticSeverity.Warning : vscode.DiagnosticSeverity.Error;
        const diag = new vscode.Diagnostic(range, d.message, sev);
        diag.source = d.source || "avon";
        if (d.code) diag.code = d.code;
        return diag;
      });
      this.diags.set(uri, list);
    }
  }
}

function startLsp(diags) {
  if (client) {
    client.stop();
    client = null;
  }
  const binPath = resolveServerBinary();
  if (!binPath) return false;
  client = new AvonLspClient(binPath, diags);
  client.start();
  return true;
}

async function maybePromptForIconTheme(context) {
  const cfg = vscode.workspace.getConfiguration("avon");
  if (!cfg.get("promptForIcons", true)) return;
  if (context.globalState.get("avon.iconPromptDismissed")) return;

  const currentTheme = vscode.workspace.getConfiguration("workbench").get("iconTheme");
  if (currentTheme === "avon-icons") return;

  const choice = await vscode.window.showInformationMessage(
    "Enable 'AVON File Icons' so .av, av.toml, and av.lock files display the AVON logo in the Explorer sidebar (keeps standard Seti icons for other languages)?",
    "Enable AVON Icons",
    "Not Now"
  );
  if (choice === "Enable AVON Icons") {
    await vscode.workspace.getConfiguration("workbench").update("iconTheme", "avon-icons", vscode.ConfigurationTarget.Global);
  } else if (choice === "Not Now") {
    await context.globalState.update("avon.iconPromptDismissed", true);
  }
}

function registerCommands(context) {
  context.subscriptions.push(
    vscode.commands.registerCommand("avon.runFile", async (uri) => {
      const target = getTargetUri(uri);
      if (!target || !target.fsPath.toLowerCase().endsWith(".av")) {
        vscode.window.showWarningMessage("Open or select an .av file to run.");
        return;
      }
      await saveIfNeeded(target);
      const cwd = path.dirname(target.fsPath);
      await runAvonCommand(["run", target.fsPath], cwd);
    }),
    vscode.commands.registerCommand("avon.buildFile", async (uri) => {
      const target = getTargetUri(uri);
      if (!target || !target.fsPath.toLowerCase().endsWith(".av")) {
        vscode.window.showWarningMessage("Open or select an .av file to build.");
        return;
      }
      await saveIfNeeded(target);
      const cwd = path.dirname(target.fsPath);
      await runAvonCommand(["build", target.fsPath, "--release"], cwd);
    }),
    vscode.commands.registerCommand("avon.checkFile", async (uri) => {
      const target = getTargetUri(uri);
      if (!target || !target.fsPath.toLowerCase().endsWith(".av")) {
        vscode.window.showWarningMessage("Open or select an .av file to check.");
        return;
      }
      await saveIfNeeded(target);
      const cwd = path.dirname(target.fsPath);
      await runAvonCommand(["check", target.fsPath], cwd);
    }),
    vscode.commands.registerCommand("avon.formatFile", async (uri) => {
      const target = getTargetUri(uri);
      if (!target || !target.fsPath.toLowerCase().endsWith(".av")) {
        vscode.window.showWarningMessage("Open or select an .av file to format.");
        return;
      }
      await saveIfNeeded(target);
      const cwd = path.dirname(target.fsPath);
      await runAvonCommand(["fmt", target.fsPath], cwd);
    }),
    vscode.commands.registerCommand("avon.runProject", async () => {
      const folder = vscode.workspace.workspaceFolders && vscode.workspace.workspaceFolders[0];
      const editorUri = getTargetUri(null);
      const startDir = editorUri ? path.dirname(editorUri.fsPath) : folder ? folder.uri.fsPath : null;
      const root = startDir ? findProjectRoot(startDir) : null;
      if (!root) {
        vscode.window.showWarningMessage("No av.toml found in the current workspace or parent directories.");
        return;
      }
      await saveIfNeeded(null);
      await runAvonCommand(["run"], root);
    }),
    vscode.commands.registerCommand("avon.testProject", async () => {
      const folder = vscode.workspace.workspaceFolders && vscode.workspace.workspaceFolders[0];
      const editorUri = getTargetUri(null);
      const startDir = editorUri ? path.dirname(editorUri.fsPath) : folder ? folder.uri.fsPath : null;
      const root = (startDir && findProjectRoot(startDir)) || (folder && folder.uri.fsPath);
      if (!root) {
        vscode.window.showWarningMessage("Open a workspace folder to run AVON tests.");
        return;
      }
      await saveIfNeeded(null);
      await runAvonCommand(["test"], root);
    }),
    vscode.commands.registerCommand("avon.packageApp", async () => {
      const folder = vscode.workspace.workspaceFolders && vscode.workspace.workspaceFolders[0];
      const editorUri = getTargetUri(null);
      const startDir = editorUri ? path.dirname(editorUri.fsPath) : folder ? folder.uri.fsPath : null;
      const root = startDir ? findProjectRoot(startDir) : null;
      if (!root) {
        vscode.window.showWarningMessage("No av.toml found. AVON packaging requires an av.toml project manifest.");
        return;
      }
      await saveIfNeeded(null);
      const args = process.platform === "win32" ? ["package", "--installer"] : ["package"];
      await runAvonCommand(args, root);
    }),
    vscode.commands.registerCommand("avon.enableIcons", async () => {
      await vscode.workspace.getConfiguration("workbench").update("iconTheme", "avon-icons", vscode.ConfigurationTarget.Global);
      vscode.window.showInformationMessage("Enabled AVON File Icons theme.");
    }),
    vscode.commands.registerCommand("avon.restartServer", async () => {
      const ok = startLsp(diagCollection);
      if (ok) {
        vscode.window.showInformationMessage("AVON Language Server restarted.");
      } else {
        await requireCompilerBinary();
      }
    })
  );
}

function activate(context) {
  diagCollection = vscode.languages.createDiagnosticCollection("avon");
  context.subscriptions.push(diagCollection);

  registerCommands(context);
  startLsp(diagCollection);
  maybePromptForIconTheme(context);

  const timers = new Map();

  context.subscriptions.push(
    vscode.window.onDidCloseTerminal((term) => {
      if (term === avonTerminal) {
        avonTerminal = null;
      }
    }),
    vscode.workspace.onDidOpenTextDocument((doc) => {
      if (doc.languageId === "avon" && client && client.ready) {
        client.didOpen(doc);
      }
    }),
    vscode.workspace.onDidChangeTextDocument((ev) => {
      const doc = ev.document;
      if (doc.languageId !== "avon" || !client || !client.ready) return;
      const key = doc.uri.toString();
      if (timers.has(key)) clearTimeout(timers.get(key));
      timers.set(
        key,
        setTimeout(() => {
          timers.delete(key);
          if (client && client.ready) client.didChange(doc);
        }, 150)
      );
    }),
    vscode.workspace.onDidSaveTextDocument((doc) => {
      if (doc.languageId === "avon" && client && client.ready) {
        client.didSave(doc);
      }
    }),
    vscode.workspace.onDidCloseTextDocument((doc) => {
      if (doc.languageId === "avon" && client && client.ready) {
        client.didClose(doc);
      }
    }),
    vscode.languages.registerHoverProvider("avon", {
      async provideHover(doc, pos) {
        if (!client || !client.ready) return null;
        const res = await client.sendRequest("textDocument/hover", {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character }
        });
        if (!res || !res.contents || !res.contents.value) return null;
        return new vscode.Hover(new vscode.MarkdownString(res.contents.value));
      }
    }),
    vscode.languages.registerDefinitionProvider("avon", {
      async provideDefinition(doc, pos) {
        if (!client || !client.ready) return null;
        const res = await client.sendRequest("textDocument/definition", {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character }
        });
        if (!res || !res.uri || !res.range) return null;
        const uri = vscode.Uri.parse(res.uri);
        const range = new vscode.Range(
          res.range.start.line,
          res.range.start.character,
          res.range.end.line,
          res.range.end.character
        );
        return new vscode.Location(uri, range);
      }
    }),
    vscode.languages.registerCompletionItemProvider(
      "avon",
      {
        async provideCompletionItems(doc, pos) {
          if (!client || !client.ready) return [];
          const res = await client.sendRequest("textDocument/completion", {
            textDocument: { uri: doc.uri.toString() },
            position: { line: pos.line, character: pos.character }
          });
          if (!Array.isArray(res)) return [];
          return res.map((it) => {
            const ci = new vscode.CompletionItem(it.label, it.kind || vscode.CompletionItemKind.Text);
            if (it.detail) ci.detail = it.detail;
            return ci;
          });
        }
      },
      ".",
      ":"
    ),
    vscode.languages.registerReferenceProvider("avon", {
      async provideReferences(doc, pos) {
        if (!client || !client.ready) return [];
        const res = await client.sendRequest("textDocument/references", {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character },
          context: { includeDeclaration: true }
        });
        if (!Array.isArray(res)) return [];
        return res.map((loc) => new vscode.Location(
          vscode.Uri.parse(loc.uri),
          new vscode.Range(loc.range.start.line, loc.range.start.character, loc.range.end.line, loc.range.end.character)
        ));
      }
    }),
    vscode.languages.registerRenameProvider("avon", {
      async provideRenameEdits(doc, pos, newName) {
        if (!client || !client.ready) return null;
        const res = await client.sendRequest("textDocument/rename", {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character },
          newName
        });
        if (!res || !res.changes) return null;
        const edit = new vscode.WorkspaceEdit();
        for (const [u, list] of Object.entries(res.changes)) {
          const uri = vscode.Uri.parse(u);
          for (const te of list) {
            edit.replace(
              uri,
              new vscode.Range(te.range.start.line, te.range.start.character, te.range.end.line, te.range.end.character),
              te.newText
            );
          }
        }
        return edit;
      }
    }),
    vscode.languages.registerDocumentFormattingEditProvider("avon", {
      async provideDocumentFormattingEdits(doc) {
        if (!client || !client.ready) return [];
        const res = await client.sendRequest("textDocument/formatting", {
          textDocument: { uri: doc.uri.toString() },
          options: { tabSize: 4, insertSpaces: true }
        });
        if (!Array.isArray(res)) return [];
        return res.map((te) => vscode.TextEdit.replace(
          new vscode.Range(te.range.start.line, te.range.start.character, te.range.end.line, te.range.end.character),
          te.newText
        ));
      }
    })
  );
}

function deactivate() {
  if (client) {
    client.stop();
    client = null;
  }
}

module.exports = { activate, deactivate };
