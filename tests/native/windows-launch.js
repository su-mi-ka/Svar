'use strict';
// Exercise native argv without a command shell parsing the test data first.
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const fs = require('node:fs');
const [exe, cwd] = process.argv.slice(2);
const args = ['', '月\n二行目', 'a"b\\', '*?[{~', '^%!&|', 'x'.repeat(12000)];
const script = "As test, plz.\na = sh <<'END'\nprintf '%s\\0' \"$@\" > argv.bin\nEND\n";
const run = spawnSync(exe, ['-', ...args], {cwd, input:script, encoding:'utf8'});
assert.equal(run.status, 0, run.stderr || run.stdout);
assert.deepEqual(fs.readFileSync(cwd + '/argv.bin'), Buffer.from(args.join('\0')+'\0'));
