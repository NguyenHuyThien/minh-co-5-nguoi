// config.test.js
// Kiểm tra cấu hình môi trường (không cần database): CORS, TRUST_PROXY, giới hạn đăng nhập

const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const path = require('node:path');

const envModule = path.join(__dirname, '..', 'src', 'config', 'env.js');

// Nạp config trong tiến trình con với biến môi trường tùy chọn, trả về config dạng JSON hoặc thông báo lỗi
function loadConfig(env) {
  const script = `try { process.stdout.write(JSON.stringify(require(${JSON.stringify(envModule)}).config)); } catch (e) { process.stdout.write('ERROR:' + e.message); }`;
  const baseEnv = { PATH: process.env.PATH, DATABASE_URL: 'postgresql://u:p@127.0.0.1:1/x_test' };
  const out = execFileSync(process.execPath, ['-e', script], { env: { ...baseEnv, ...env }, encoding: 'utf8' });
  return out.startsWith('ERROR:') ? { error: out.slice(6) } : JSON.parse(out);
}

describe('Cấu hình môi trường', () => {
  it('CORS_ORIGIN mặc định là * ở cả development và production', () => {
    assert.equal(loadConfig({ NODE_ENV: 'development' }).CORS_ORIGIN, '*');
    assert.equal(loadConfig({ NODE_ENV: 'production' }).CORS_ORIGIN, '*');
    assert.equal(loadConfig({ NODE_ENV: 'production', CORS_ORIGIN: '' }).CORS_ORIGIN, '*');
  });

  it('CORS_ORIGIN khai báo thì giữ nguyên giá trị (cách hoạt động ban đầu)', () => {
    assert.equal(loadConfig({ CORS_ORIGIN: '*' }).CORS_ORIGIN, '*');
    assert.equal(loadConfig({ CORS_ORIGIN: 'https://a.example' }).CORS_ORIGIN, 'https://a.example');
  });

  it('TRUST_PROXY: production mặc định 1, development tắt, từ chối "true"', () => {
    assert.equal(loadConfig({ NODE_ENV: 'production' }).TRUST_PROXY, 1);
    assert.equal(loadConfig({ NODE_ENV: 'development' }).TRUST_PROXY, false);
    assert.equal(loadConfig({ NODE_ENV: 'production', TRUST_PROXY: '2' }).TRUST_PROXY, 2);
    assert.equal(loadConfig({ NODE_ENV: 'production', TRUST_PROXY: 'false' }).TRUST_PROXY, false);
    assert.match(loadConfig({ TRUST_PROXY: 'true' }).error, /unsafe/);
  });

  it('giới hạn đăng nhập mặc định 10 lần / 15 phút và kiểm tra giá trị sai', () => {
    const cfg = loadConfig({});
    assert.equal(cfg.LOGIN_RATE_LIMIT_MAX, 10);
    assert.equal(cfg.LOGIN_RATE_LIMIT_WINDOW_MINUTES, 15);
    assert.equal(loadConfig({ LOGIN_RATE_LIMIT_MAX: '5' }).LOGIN_RATE_LIMIT_MAX, 5);
    assert.match(loadConfig({ LOGIN_RATE_LIMIT_MAX: '0' }).error, /positive integer/);
    assert.match(loadConfig({ LOGIN_RATE_LIMIT_WINDOW_MINUTES: 'abc' }).error, /positive integer/);
  });
});
