const { testConnection, closePool } = require('./database');

// Loại bỏ chuỗi kết nối nhạy cảm khỏi thông báo lỗi
function sanitize(message) {
  return String(message).replace(/postgres(?:ql)?:\/\/\S+/gi, '[redacted connection string]');
}

// Chạy quy trình chính của module
async function main() {
  try {
    await testConnection();
    console.log('PostgreSQL connection successful (SELECT 1).');
    process.exitCode = 0;
  } catch (error) {
    console.error('PostgreSQL connection failed.');
    console.error(`Reason: ${sanitize(error.message)}`);

    if (error.code) {
      console.error(`Code: ${error.code}`);
    }

    process.exitCode = 1;
  } finally {
    await closePool();
  }
}

main().catch((error) => {
  console.error(`Unexpected error: ${sanitize(error.message)}`);
  process.exitCode = 1;
});
