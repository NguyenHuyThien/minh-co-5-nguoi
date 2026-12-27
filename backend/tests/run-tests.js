// run-tests.js
// Chạy toàn bộ tests/*.test.js bằng bộ chạy test có sẵn của Node.js (không cần thư viện ngoài)
// Mỗi file chạy trong một tiến trình riêng; chạy lần lượt vì các test dùng chung một database kiểm thử.

const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const files = fs
  .readdirSync(__dirname)
  .filter((name) => name.endsWith('.test.js'))
  .sort()
  .map((name) => path.join(__dirname, name));

const result = spawnSync(process.execPath, ['--test', '--test-concurrency=1', ...files], { stdio: 'inherit' });
process.exit(result.status === null ? 1 : result.status);
