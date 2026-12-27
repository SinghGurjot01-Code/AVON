// Minimal Node.js host runner for AVON-compiled wasm32 modules.
// Usage: node examples/web/run_wasm.mjs <path/to/file.wasm>
import fs from "node:fs";

const wasmPath = process.argv[2] || "build/wasm_demo.wasm";
const bytes = fs.readFileSync(wasmPath);
let memory;
const dec = new TextDecoder("utf-8");

const imports = {
  avon: {
    print_str(ptr, len) {
      console.log(dec.decode(new Uint8Array(memory.buffer, ptr, len)));
    },
    print_i64(v) {
      console.log(v.toString());
    },
    print_u64(v) {
      console.log(BigInt.asUintN(64, v).toString());
    },
    print_bool(v) {
      console.log(v !== 0 ? "true" : "false");
    },
    print_char(v) {
      console.log(String.fromCodePoint(v));
    },
    print_f64(v) {
      console.log(String(v));
    },
  },
};

const { instance } = await WebAssembly.instantiate(bytes, imports);
memory = instance.exports.memory;
if (typeof instance.exports._start === "function") {
  instance.exports._start();
}
if (typeof instance.exports.fib === "function") {
  console.log(`export fib(12)=${instance.exports.fib(12n)}`);
}
