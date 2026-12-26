"use strict";

const vscode = require("vscode");
const { spawn } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

let client = null;
let diagCollection = null;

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
        path.join(os.homedir(), ".local", "bin", "av"),
        "/usr/local/bin/av",
        "/usr/bin/av"
      ];

  for (const cand of fallbacks) {
    if (cand && fs.existsSync(cand)) return cand;
  }
  return null;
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
    try {
      this.sendRequest("shutdown", null).finally(() => {
        this.sendNotification("exit", null);
        if (this.proc) {
          this.proc.kill();
          this.proc = null;
        }
      });
    } catch (_) {
      if (this.proc) {
        this.proc.kill();
        this.proc = null;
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
        const diag = new vscode.Diagnostic(range, d.message, vscode.DiagnosticSeverity.Error);
        diag.source = d.source || "avon";
        if (d.code) diag.code = d.code;
        return diag;
      });
      this.diags.set(uri, list);
    }
  }
}

function activate(context) {
  const binPath = resolveServerBinary();
  if (!binPath) {
    return;
  }

  diagCollection = vscode.languages.createDiagnosticCollection("avon");
  context.subscriptions.push(diagCollection);

  client = new AvonLspClient(binPath, diagCollection);
  client.start();

  const timers = new Map();

  context.subscriptions.push(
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
    )
  );
}

function deactivate() {
  if (client) {
    client.stop();
    client = null;
  }
}

module.exports = { activate, deactivate };
