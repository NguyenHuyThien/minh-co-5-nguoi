// cors-production.test.js
// CORS ở môi trường production: không có CORS_ORIGIN thì cho phép mọi origin (*), kể cả production

const { before, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

t.setupEnv({ nodeEnv: 'production' });

describe('CORS (production, không có CORS_ORIGIN)', () => {
  let app;
  before(async () => {
    app = await t.startApp();
  });
  after(() => app.close());

  it('cho phép mọi origin bằng *', async () => {
    const res = await app.call('GET', '/health', { headers: { origin: 'https://bat-ky.example' } });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
  });

  it('preflight OPTIONS thành công và không bật credentials', async () => {
    const res = await app.call('OPTIONS', '/api/products', {
      headers: {
        origin: 'https://bat-ky.example',
        'access-control-request-method': 'GET',
        'access-control-request-headers': 'authorization,content-type',
      },
    });
    assert.equal(res.status, 204);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
    assert.equal(res.headers.get('access-control-allow-credentials'), null);
  });

  it('request không có Origin (app native) vẫn hoạt động', async () => {
    assert.equal((await app.call('GET', '/health')).status, 200);
  });
});
