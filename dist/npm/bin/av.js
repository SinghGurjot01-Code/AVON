#!/usr/bin/env node
"use strict";

const { spawnSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const avExe = path.join(__dirname, "av.exe");
if (!fs.existsSync(avExe)) {
  console.error("error: AVON native compiler binary not found at " + avExe);
  console.error("Run 'npm rebuild avon-lang' on a supported Windows x86-64 system.");
  process.exit(1);
}

const result = spawnSync(avExe, process.argv.slice(2), { stdio: "inherit" });
if (result.error) {
  console.error("error: failed to launch av.exe:", result.error.message);
  process.exit(1);
}
process.exit(result.status === null ? 1 : result.status);
