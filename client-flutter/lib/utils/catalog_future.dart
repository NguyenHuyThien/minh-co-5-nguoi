// FutureBuilder gắn listener ở frame kế tiếp. Theo dõi lỗi ngay để response
// hoàn tất sớm không trở thành lỗi chưa xử lý; FutureBuilder vẫn nhận cùng lỗi.
Future<T> observeCatalogLoad<T>(Future<T> request) {
  request.ignore();
  return request;
}
