#!/usr/bin/env node
"use strict";

const { spawnSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const binName = process.platform === "win32" ? "av.exe" : "av";
const avBin = path.join(__dirname, binName);
if (!fs.existsSync(avBin)) {
  console.error("error: AVON native compiler binary not found at " + avBin);
  console.error("Run 'npm rebuild avon-lang' on a supported Windows or Linux x86-64 system.");
  process.exit(1);
}

const result = spawnSync(avBin, process.argv.slice(2), { stdio: "inherit" });
if (result.error) {
  console.error("error: failed to launch " + binName + ":", result.error.message);
  process.exit(1);
}
process.exit(result.status === null ? 1 : result.status);
