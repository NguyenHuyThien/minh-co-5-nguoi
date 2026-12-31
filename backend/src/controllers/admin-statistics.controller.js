// admin-statistics.controller.js
// Tầng controller tiếp nhận request thống kê admin và trả response JSON chuẩn snake_case

const adminStatisticsService = require('../services/admin-statistics.service');

// Xử lý request lấy thống kê tổng quan cho admin
async function getOverview(req, res, next) {
  try {
    const data = await adminStatisticsService.getOverviewStatistics(req.user.id, req.statisticsFilter);
    res.status(200).json({
      success: true,
      data,
    });
  } catch (error) {
    next(error);
  }
}

// Xử lý request lấy thống kê doanh thu theo ngày, tháng, năm hoặc khoảng thời gian
async function getRevenue(req, res, next) {
  try {
    const data = await adminStatisticsService.getRevenueStatistics(req.user.id, req.statisticsFilter);
    res.status(200).json({
      success: true,
      data,
    });
  } catch (error) {
    next(error);
  }
}

// Xử lý request lấy thống kê số lượng sạp hoạt động theo từng chợ
async function getActiveStalls(req, res, next) {
  try {
    const data = await adminStatisticsService.getActiveStallsStatistics(req.user.id, req.statisticsFilter);
    res.status(200).json({
      success: true,
      data,
    });
  } catch (error) {
    next(error);
  }
}

// Xử lý request lấy thống kê tình trạng đơn hàng theo các trạng thái
async function getOrderStatus(req, res, next) {
  try {
    const data = await adminStatisticsService.getOrderStatusStatistics(req.user.id, req.statisticsFilter);
    res.status(200).json({
      success: true,
      data,
    });
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getOverview,
  getRevenue,
  getActiveStalls,
  getOrderStatus,
};
