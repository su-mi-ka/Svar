// 本物の境目の柵（親 = Windows のネイティブの Node）。tests/test.sh から呼ぶ。
//
//   node driver.js BASH SVAR PROBE WORK TIMEOUT
//
// 親は child_process.spawnSync（libuv が一本のコマンドラインに包む）。
// 出力は「鍵=値」の行で、ASCII だけ。鍵の意味は tests/test.sh の native_fences。
'use strict';
const { spawnSync } = require('child_process');
const crypto = require('crypto');

const [BASH, SVAR, PROBE, WORK, TIMEOUT] = process.argv.slice(2, 7);
const BS = String.fromCharCode(92);
const CMD = "printf '%s" + BS + "n' 'C:" + BS + BS + 'Users' + BS + BS + "seraph'"; // 33 バイト（指示書の P1）
const LONG = 'echo START ' + 'a'.repeat(9000) + ' ; echo END';
const CASES = {
  brace: ['', ['--as', 't', '--reject', 'E[0-9]{3}', '-c', 'echo E501 line too long'], ['E[0-9]{3}']],
  star: ['g', ['--as', 't', '--reject', 'fail*', '-c', 'echo 3 failed'], ['fail*']],
  bs: ['', ['--as', 't', '--reject', BS + '[ERROR' + BS + ']', '-c', 'echo all OK'], [BS + '[ERROR' + BS + ']']],
  bs2: ['', ['--as', 't', '-c', CMD], [CMD]],
  newline: ['', ['--as', 't', '-c', 'a\nb'], ['a\nb']],
  quote: ['', ['--as', 't', '--reject', 'x"y', '-c', 'echo hi'], ['x"y']],
  at: ['actor', ['--as', '@note', '-c', 'echo hi'], ['@note', 'tail']],
};
if (Buffer.byteLength(CMD) !== 33) throw new Error('CMD は 33 バイトのはず');

const sha = (args) => crypto.createHash('sha256')
  .update(Buffer.concat(args.map((a) => Buffer.concat([Buffer.from(a, 'utf8'), Buffer.from([0])])))).digest('hex');
const run = (argv, sub = '', input = '') => {
  const r = spawnSync(argv[0], argv.slice(1), { cwd: WORK + (sub ? '/' + sub : ''), input, timeout: 120000 });
  if (r.error) throw r.error;
  return r;
};
const out = [];
for (const [name, [sub, args, seed]] of Object.entries(CASES)) {
  const got = run([BASH, PROBE, ...seed], sub).stdout.toString('ascii').trim().split(/\s+/);
  const arrived = got.slice(1).map((x) => Buffer.from(x, 'base64').toString('utf8'));
  const intact = arrived.length === seed.length && arrived.every((x, i) => x === seed[i]);
  out.push(`raw_${name}=${intact ? 'intact' : 'altered'} ${got.join(' ')}`);
  out.push(`sv_${name}=${run([BASH, SVAR, ...args], sub).status}`);
  out.push(`sv_${name}_h=${run([BASH, SVAR, '--argv-sha256', sha(args), ...args], sub).status}`);
}
const ok = ['--as', 't', '-c', 'echo hi'];
let r = run([BASH, SVAR, '--argv-sha256', sha(ok), ...ok]);
out.push(`sv_ok_h=${r.status}`);
out.push(`sv_ok_h_hi=${r.stdout.toString('utf8').includes('"out":"hi"') ? 1 : 0}`);
out.push(`sv_ok=${run([BASH, SVAR, ...ok]).status}`);
out.push(`sv_hop=${run([TIMEOUT, '60', BASH, SVAR, ...ok]).status}`);
out.push(`sv_hop_h=${run([TIMEOUT, '60', BASH, SVAR, '--argv-sha256', sha(ok), ...ok]).status}`);
const lng = ['--as', 't', '-c', LONG];
out.push(`sv_len_h=${run([BASH, SVAR, '--argv-sha256', sha(lng), ...lng]).status}`);
const s = ['--as', 't', '-s'];
out.push(`sv_s=${run([BASH, SVAR, ...s], '', CMD).status}`);
r = run([BASH, SVAR, '--argv-sha256', sha(s), ...s], '', CMD);
out.push(`sv_s_h=${r.status}`);
const wantOut = '"out":"' + CMD.split("'")[3].split(BS).join(BS + BS) + '"';
out.push(`sv_s_h_intact=${r.stdout.toString('utf8').includes(wantOut) ? 1 : 0}`);
out.push('node_version=' + process.version);
process.stdout.write(out.join('\n') + '\n');
