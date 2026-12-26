"use strict";

const crypto = require("crypto");
const { execFileSync } = require("child_process");
const fs = require("fs");
const https = require("https");
const os = require("os");
const path = require("path");

const pkg = require("../package.json");
const VERSION = pkg.version;
const REPO = "SinghGurjot01-Code/AVON";
const BASE_URL = `https://github.com/${REPO}/releases/download/v${VERSION}`;

let ARCHIVE = null;
if (process.platform === "win32" && process.arch === "x64") {
  ARCHIVE = `avon-v${VERSION}-windows-x86_64.zip`;
} else if (process.platform === "linux" && process.arch === "x64") {
  ARCHIVE = `avon-v${VERSION}-linux-x86_64.tar.gz`;
} else {
  console.error(
    `avon-lang v${VERSION} ships prebuilt native binaries for Windows x86-64 (win32-x64) and Linux x86-64 (linux-x64).\n` +
    `Detected: ${process.platform}-${process.arch}.`
  );
  process.exit(1);
}

function download(url, dest, redirects = 5) {
  return new Promise((resolve, reject) => {
    if (redirects <= 0) return reject(new Error("Too many redirects"));
    https
      .get(url, { headers: { "User-Agent": `avon-lang/${VERSION}` } }, (res) => {
        if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
          res.resume();
          return resolve(download(res.headers.location, dest, redirects - 1));
        }
        if (res.statusCode !== 200) {
          res.resume();
          return reject(new Error(`HTTP ${res.statusCode} fetching ${url}`));
        }
        const out = fs.createWriteStream(dest);
        res.pipe(out);
        out.on("finish", () => out.close(resolve));
        out.on("error", reject);
      })
      .on("error", reject);
  });
}

function sha256File(filePath) {
  const hash = crypto.createHash("sha256");
  hash.update(fs.readFileSync(filePath));
  return hash.digest("hex").toUpperCase();
}

function detectWindowsOpenCommand() {
  const candidates = [
    process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, "Programs", "Microsoft VS Code", "Code.exe"),
    process.env.ProgramFiles && path.join(process.env.ProgramFiles, "Microsoft VS Code", "Code.exe"),
    process.env["ProgramFiles(x86)"] && path.join(process.env["ProgramFiles(x86)"], "Microsoft VS Code", "Code.exe")
  ].filter(Boolean);

  for (const cand of candidates) {
    if (fs.existsSync(cand)) {
      return `"${cand}" "%1"`;
    }
  }
  return 'notepad.exe "%1"';
}

function installVsCodeExtension(rootDir) {
  try {
    const vscodeSrc = path.join(rootDir, "editors", "vscode");
    const vscodeHome = path.join(os.homedir(), ".vscode");
    if (!fs.existsSync(vscodeSrc) || !fs.existsSync(vscodeHome)) {
      return;
    }
    const extRoot = path.join(vscodeHome, "extensions");
    fs.mkdirSync(extRoot, { recursive: true });
    for (const entry of fs.readdirSync(extRoot, { withFileTypes: true })) {
      if (entry.isDirectory() && entry.name.startsWith("laroft.avon-lang-")) {
        fs.rmSync(path.join(extRoot, entry.name), { recursive: true, force: true });
      }
    }
    const extDst = path.join(extRoot, `laroft.avon-lang-${VERSION}`);
    fs.cpSync(vscodeSrc, extDst, { recursive: true, force: true });
    console.log(`[avon-lang] Installed VS Code extension: ${extDst}`);
  } catch (_) {
    // Non-fatal if VS Code extensions directory is not writable
  }
}

async function main() {
  const rootDir = path.resolve(__dirname, "..");
  const tmpDir = path.join(rootDir, ".download_tmp");
  fs.mkdirSync(tmpDir, { recursive: true });

  const sumsPath = path.join(tmpDir, "SHA256SUMS.txt");
  const archivePath = path.join(tmpDir, ARCHIVE);

  console.log(`[avon-lang] Downloading ${ARCHIVE} and SHA256SUMS.txt...`);
  await download(`${BASE_URL}/SHA256SUMS.txt`, sumsPath);
  await download(`${BASE_URL}/${ARCHIVE}`, archivePath);

  const sumsText = fs.readFileSync(sumsPath, "utf8");
  const match = sumsText
    .split(/\r?\n/)
    .map((l) => l.trim())
    .find((l) => l.endsWith(`  ${ARCHIVE}`));
  if (!match) {
    throw new Error(`Checksum entry for ${ARCHIVE} not found in SHA256SUMS.txt`);
  }
  const expectedHash = match.split(/\s+/)[0].toUpperCase();
  const actualHash = sha256File(archivePath);
  if (actualHash !== expectedHash) {
    fs.rmSync(tmpDir, { recursive: true, force: true });
    throw new Error(
      `SHA-256 verification FAILED for ${ARCHIVE}!\n` +
      `  Expected: ${expectedHash}\n` +
      `  Actual:   ${actualHash}\n` +
      `Refusing to extract or install unverified binary.`
    );
  }
  console.log(`[avon-lang] Verified SHA-256: ${actualHash}`);

  if (process.platform === "win32") {
    execFileSync(
      "powershell",
      [
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        `Expand-Archive -Path '${archivePath.replace(/'/g, "''")}' -DestinationPath '${rootDir.replace(/'/g, "''")}' -Force`
      ],
      { stdio: "inherit" }
    );
  } else {
    execFileSync("tar", ["-xzf", archivePath, "-C", rootDir], { stdio: "inherit" });
    const avLinux = path.join(rootDir, "bin", "av");
    if (fs.existsSync(avLinux)) {
      fs.chmodSync(avLinux, 0o755);
    }
  }

  fs.rmSync(tmpDir, { recursive: true, force: true });

  // Best-effort on Windows: register `.av` File Explorer icon + default open command (HKCU, no admin required)
  if (process.platform === "win32") {
    const fileIco = path.join(rootDir, "assets", "avon-file.ico");
    const avExe = path.join(rootDir, "bin", "av.exe");
    if (fs.existsSync(fileIco)) {
      try {
        const icoEsc = fileIco.replace(/'/g, "''");
        const exeEsc = avExe.replace(/'/g, "''");
        const openCmdEsc = detectWindowsOpenCommand().replace(/'/g, "''");
        const psScript = [
          "$ext='HKCU:\\Software\\Classes\\.av';",
          "$prog='HKCU:\\Software\\Classes\\AVON.SourceFile';",
          "New-Item -Path $ext -Force | Out-Null;",
          "Set-ItemProperty -Path $ext -Name '(Default)' -Value 'AVON.SourceFile';",
          "Set-ItemProperty -Path $ext -Name 'Content Type' -Value 'text/plain';",
          "Set-ItemProperty -Path $ext -Name 'PerceivedType' -Value 'text';",
          "New-Item -Path $prog -Force | Out-Null;",
          "Set-ItemProperty -Path $prog -Name '(Default)' -Value 'AVON Source File';",
          "New-Item -Path \"$prog\\DefaultIcon\" -Force | Out-Null;",
          `Set-ItemProperty -Path "$prog\\DefaultIcon" -Name '(Default)' -Value '"${icoEsc}",0';`,
          "New-Item -Path \"$prog\\shell\" -Force | Out-Null;",
          "Set-ItemProperty -Path \"$prog\\shell\" -Name '(Default)' -Value 'open';",
          "New-Item -Path \"$prog\\shell\\open\\command\" -Force | Out-Null;",
          `Set-ItemProperty -Path "$prog\\shell\\open\\command" -Name '(Default)' -Value '${openCmdEsc}';`,
          "New-Item -Path \"$prog\\shell\\RunWithAVON\\command\" -Force | Out-Null;",
          "Set-ItemProperty -Path \"$prog\\shell\\RunWithAVON\" -Name '(Default)' -Value 'Run with AVON';",
          `Set-ItemProperty -Path "$prog\\shell\\RunWithAVON" -Name 'Icon' -Value '"${icoEsc}",0';`,
          `Set-ItemProperty -Path "$prog\\shell\\RunWithAVON\\command" -Name '(Default)' -Value 'cmd.exe /k ""${exeEsc}" run "%1""';`,
          "Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public static class AvSh{[DllImport(\"shell32.dll\")]public static extern void SHChangeNotify(uint e,uint f,IntPtr a,IntPtr b);}' -ErrorAction SilentlyContinue;",
          "[AvSh]::SHChangeNotify(0x08000000,0,[IntPtr]::Zero,[IntPtr]::Zero);"
        ].join(" ");
        execFileSync("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", psScript], { stdio: "ignore" });
        console.log(`[avon-lang] Registered .av Windows File Explorer icon and open handler.`);
      } catch (_) {
        // Non-fatal if Windows policy restricts HKCU registry updates
      }
    }
  }

  installVsCodeExtension(rootDir);

  console.log(`[avon-lang] Installed AVON v${VERSION} native toolchain.`);
}

main().catch((err) => {
  console.error("[avon-lang] Install failed:", err.message);
  process.exit(1);
});
