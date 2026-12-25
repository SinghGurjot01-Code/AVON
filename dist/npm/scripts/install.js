"use strict";

const crypto = require("crypto");
const { execFileSync } = require("child_process");
const fs = require("fs");
const https = require("https");
const path = require("path");

const pkg = require("../package.json");
const VERSION = pkg.version;
const REPO = "SinghGurjot01-Code/AVON";
const ARCHIVE = `avon-v${VERSION}-windows-x86_64.zip`;
const BASE_URL = `https://github.com/${REPO}/releases/download/v${VERSION}`;

if (process.platform !== "win32" || process.arch !== "x64") {
  console.error(
    `avon-lang v${VERSION} currently ships prebuilt native binaries for Windows x86-64 (win32-x64) only.\n` +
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

async function main() {
  const rootDir = path.resolve(__dirname, "..");
  const tmpDir = path.join(rootDir, ".download_tmp");
  fs.mkdirSync(tmpDir, { recursive: true });

  const sumsPath = path.join(tmpDir, "SHA256SUMS.txt");
  const zipPath = path.join(tmpDir, ARCHIVE);

  console.log(`[avon-lang] Downloading ${ARCHIVE} and SHA256SUMS.txt...`);
  await download(`${BASE_URL}/SHA256SUMS.txt`, sumsPath);
  await download(`${BASE_URL}/${ARCHIVE}`, zipPath);

  const sumsText = fs.readFileSync(sumsPath, "utf8");
  const match = sumsText
    .split(/\r?\n/)
    .map((l) => l.trim())
    .find((l) => l.endsWith(`  ${ARCHIVE}`));
  if (!match) {
    throw new Error(`Checksum entry for ${ARCHIVE} not found in SHA256SUMS.txt`);
  }
  const expectedHash = match.split(/\s+/)[0].toUpperCase();
  const actualHash = sha256File(zipPath);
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

  execFileSync(
    "powershell",
    [
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-Command",
      `Expand-Archive -Path '${zipPath.replace(/'/g, "''")}' -DestinationPath '${rootDir.replace(/'/g, "''")}' -Force`
    ],
    { stdio: "inherit" }
  );

  fs.rmSync(tmpDir, { recursive: true, force: true });
  console.log(`[avon-lang] Installed AVON v${VERSION} native toolchain.`);
}

main().catch((err) => {
  console.error("[avon-lang] Install failed:", err.message);
  process.exit(1);
});
