// stall.service.js
// Tầng service chứa nghiệp vụ sạp, khóa/mở khóa sạp, yêu cầu mở khóa, xử lý đơn bị ảnh hưởng và hoàn tồn kho

const { randomUUID } = require('crypto');
const authRepository = require('../repositories/auth.repository');
const stallRepository = require('../repositories/stall.repository');
const stallUnlockRepository = require('../repositories/stall-unlock.repository');
const orderRepository = require('../repositories/order.repository');
const notificationRepository = require('../repositories/notification.repository');
const orderService = require('./order.service');
const storage = require('../utils/supabase-storage');
const { USER_ROLES } = require('../constants/roles');
const { PAYMENT_METHODS } = require('../utils/vietqr');
const {
  STALL_STATUS_TRANSITIONS,
  AUTO_ADJUSTABLE_ORDER_STATUSES,
  MANUAL_REVIEW_ORDER_STATUSES,
} = require('../constants/stall-statuses');

// Tạo lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  return err;
}

// Kiểm tra tài khoản tiểu thương tồn tại, đang hoạt động và đúng role merchant trong database
async function requireActiveMerchant(userId) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.MERCHANT) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
  }
  return user;
}

// Kiểm tra tài khoản Admin tồn tại, đang hoạt động và đúng role admin trong database
async function requireActiveAdmin(actor) {
  if (!actor || !actor.id || actor.role !== USER_ROLES.ADMIN) {
    throw createError('Forbidden: insufficient role', 403, 'FORBIDDEN');
  }
  const user = await authRepository.findById(actor.id);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.ADMIN) {
    throw createError('Admin access required', 403, 'FORBIDDEN');
  }
  return user;
}

// Hoàn tồn kho đúng một lần cho một dòng chi tiết đơn hàng (dựa trên unique index stock_movements và stock_restored_at)
async function restoreOrderItemStockOnce(item, movementType, reason, actorId, client) {
  const lockedItem = typeof orderRepository.lockOrderItemForStockRestore === 'function'
    ? await orderRepository.lockOrderItemForStockRestore(item.id, client)
    : item;
  if (!lockedItem || lockedItem.stock_deducted === false || lockedItem.stock_restored_at) {
    return false;
  }

  const inserted = await orderRepository.recordRestoreMovementOnce(
    {
      orderId: lockedItem.order_id,
      orderItemId: lockedItem.id,
      productId: lockedItem.product_id,
      quantity: lockedItem.quantity,
      movementType,
      reason,
      performedBy: actorId,
    },
    client
  );
  const existingMovement = !inserted && typeof orderRepository.findRestoreMovement === 'function'
    ? await orderRepository.findRestoreMovement(lockedItem.id, client)
    : null;
  if (!inserted && !existingMovement) {
    return false;
  }

  const restocked = await orderRepository.restockProduct(lockedItem.product_id, lockedItem.quantity, client);
  if (!restocked) {
    throw new Error(`Failed to restock product for order item ${lockedItem.id}`);
  }
  const marked = await orderRepository.markOrderItemRestored(lockedItem.id, lockedItem.quantity, client);
  if (!marked) {
    throw new Error(`Failed to mark order item ${lockedItem.id} as restored`);
  }
  return true;
}

// Xử lý toàn bộ các đơn hàng chưa hoàn tất có chứa sản phẩm thuộc sạp vừa bị khóa trong cùng transaction
async function handleOrdersForLockedStall(stall, lockReason, actorId, client) {
  const cancelledOrders = [];
  const partiallyUpdatedOrders = [];
  const requiresManualReviewOrders = [];
  const restoredProducts = [];
  const notificationsToInsert = [];

  const affectedOrderIds = await stallRepository.findAffectedOrderIdsByStall(stall.id, client);
  if (affectedOrderIds.length === 0) {
    return {
      cancelledOrders,
      partiallyUpdatedOrders,
      requiresManualReviewOrders,
      restoredProducts,
      notificationsToInsert,
    };
  }

  // Khóa đơn hàng theo thứ tự ID tăng dần, sau đó khóa toàn bộ dòng hàng và sản phẩm liên quan theo thứ tự nhất quán
  const lockedOrders = await stallRepository.lockOrdersByIds(affectedOrderIds, client);
  const allItems = await stallRepository.lockOrderItemsByOrderIds(affectedOrderIds, client);

  const itemsByOrderId = new Map();
  const productIdsToLock = new Set();
  for (const item of allItems) {
    if (!itemsByOrderId.has(item.order_id)) {
      itemsByOrderId.set(item.order_id, []);
    }
    itemsByOrderId.get(item.order_id).push(item);
    if (item.stall_id === stall.id && item.item_status === 'active') {
      productIdsToLock.add(item.product_id);
    }
  }

  if (productIdsToLock.size > 0) {
    await orderRepository.lockProductsForUpdate([...productIdsToLock].sort(), client);
  }

  const activeAdminIds = await notificationRepository.findActiveAdminIds(client);
  const stallLabel = `${stall.name} (${stall.stall_code})`;

  for (const order of lockedOrders) {
    const orderItems = itemsByOrderId.get(order.id) || [];
    const lockedActiveItems = orderItems.filter(
      (item) => item.stall_id === stall.id && item.item_status === 'active'
    );
    if (lockedActiveItems.length === 0) {
      continue;
    }

    const otherActiveItems = orderItems.filter(
      (item) => item.stall_id !== stall.id && item.item_status === 'active'
    );

    if (MANUAL_REVIEW_ORDER_STATUSES.includes(order.status)) {
      const warningNote = `Đơn hàng đang ở trạng thái ${order.status} có sản phẩm thuộc sạp bị khóa ${stallLabel}. BQL cần kiểm tra thủ công (không tự loại món, hủy đơn hoặc hoàn tồn kho). Lý do khóa: ${lockReason}`;
      if (typeof orderRepository.markOrderManualReviewRequired === 'function') {
        await orderRepository.markOrderManualReviewRequired(order.id, warningNote, client);
      }
      await orderRepository.createOrderStatusHistory(
        {
          orderId: order.id,
          oldStatus: order.status,
          newStatus: order.status,
          changedBy: actorId,
          note: warningNote,
        },
        client
      );
      requiresManualReviewOrders.push({
        order_id: order.id,
        status: order.status,
        manual_review_required: true,
        reason_code: 'IN_PROGRESS_REQUIRES_MANUAL_REVIEW',
        affected_item_ids: lockedActiveItems.map((item) => item.id),
      });

      if (order.shopper_id) {
        notificationsToInsert.push({
          userId: order.shopper_id,
          type: 'order_stall_locked_manual_review',
          title: 'Cảnh báo đơn đang xử lý có sạp bị khóa',
          message: warningNote,
          entityType: 'order',
          entityId: order.id,
          metadata: { stall_id: stall.id, stall_code: stall.stall_code, order_status: order.status },
        });
      }
      for (const adminId of activeAdminIds) {
        notificationsToInsert.push({
          userId: adminId,
          type: 'order_stall_locked_manual_review',
          title: 'Cần kiểm tra thủ công đơn đang xử lý',
          message: warningNote,
          entityType: 'order',
          entityId: order.id,
          metadata: { stall_id: stall.id, stall_code: stall.stall_code, order_status: order.status },
        });
      }
      continue;
    }

    if (!AUTO_ADJUSTABLE_ORDER_STATUSES.includes(order.status)) {
      continue;
    }

    const isPaidQr =
      (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
      order.payment_status === 'paid';

    if (otherActiveItems.length === 0) {
      // Đơn chỉ còn sản phẩm thuộc sạp bị khóa -> hủy toàn bộ đơn, hoàn tồn kho 1 lần, ghi hoàn tiền nếu QR đã thanh toán
      const cancelReason = `Đơn hàng bị hủy do sạp ${stallLabel} bị khóa: ${lockReason}`;
      for (const item of lockedActiveItems) {
        const restored = await restoreOrderItemStockOnce(
          item,
          'restore_order_cancelled',
          cancelReason,
          actorId,
          client
        );
        if (restored) {
          restoredProducts.push({
            order_id: order.id,
            order_item_id: item.id,
            product_id: item.product_id,
            quantity: item.quantity,
            movement_type: 'restore_order_cancelled',
          });
        }
      }

      if (typeof orderRepository.freezeOrderOriginalAmounts === 'function') {
        await orderRepository.freezeOrderOriginalAmounts(
          order.id,
          order.subtotal,
          order.total_amount,
          client
        );
      }

      await orderRepository.cancelOrderRow(order.id, cancelReason, client);
      await orderRepository.createOrderStatusHistory(
        {
          orderId: order.id,
          oldStatus: order.status,
          newStatus: 'cancelled',
          changedBy: actorId,
          note: cancelReason,
        },
        client
      );

      let createdRefund = null;
      if (isPaidQr && typeof orderRepository.createOrderRefund === 'function') {
        const existingRefunds =
          typeof orderRepository.findOrderRefundsByOrderId === 'function'
            ? await orderRepository.findOrderRefundsByOrderId(order.id, client)
            : [];
        const paidAmountCents = orderService.resolvePaidAmountCents(order);
        const existingRefundCents = orderService.sumNonCancelledRefundCents(existingRefunds);
        const remainingRefundCents = paidAmountCents - existingRefundCents;
        if (remainingRefundCents > 0n) {
          const refundType = existingRefundCents === 0n ? 'full' : 'partial';
          const refundAmount = orderService.formatCentsToDecimal(remainingRefundCents);
          createdRefund = await orderRepository.createOrderRefund(
            {
              orderId: order.id,
              marketId: order.market_id,
              refundType,
              triggerSource: 'stall_locked_cancel',
              triggerStallId: stall.id,
              amount: refundAmount,
              idempotencyKey: `stall_lock_cancel:${order.id}:${stall.id}`,
              reason: `Hoàn tiền đơn bị hủy do khóa sạp ${stallLabel} (tính đủ phần chưa hoàn gồm phí đi chợ hộ): ${lockReason}`,
              createdBy: actorId,
            },
            client
          );
          if (createdRefund) {
            notificationsToInsert.push({
              userId: order.customer_id,
              type: 'order_refund_created',
              title: 'Đã ghi nhận yêu cầu hoàn tiền',
              message: `Đơn hàng bị hủy do sạp ${stallLabel} bị khóa. BQL đã tạo khoản chờ hoàn tiền thủ công ${createdRefund.amount} VND.`,
              entityType: 'order',
              entityId: order.id,
              metadata: {
                refund_id: createdRefund.id,
                amount: createdRefund.amount,
                refund_type: refundType,
                trigger_source: 'stall_locked_cancel',
                stall_id: stall.id,
              },
            });
            for (const adminId of activeAdminIds) {
              notificationsToInsert.push({
                userId: adminId,
                type: 'order_refund_created',
                title: 'Cần hoàn tiền thủ công đơn QR đã hủy',
                message: `Đơn ${order.id} bị hủy do khóa sạp ${stallLabel}; cần hoàn thủ công ${createdRefund.amount} VND.`,
                entityType: 'order',
                entityId: order.id,
                metadata: {
                  refund_id: createdRefund.id,
                  amount: createdRefund.amount,
                  refund_type: refundType,
                  trigger_source: 'stall_locked_cancel',
                  stall_id: stall.id,
                },
              });
            }
          }
        }
      }

      cancelledOrders.push({
        order_id: order.id,
        previous_status: order.status,
        cancellation_reason: cancelReason,
        refund_created: createdRefund !== null,
        refund_id: createdRefund ? createdRefund.id : null,
        refund_amount: createdRefund ? createdRefund.amount : null,
      });

      notificationsToInsert.push({
        userId: order.customer_id,
        type: 'order_cancelled_stall_locked',
        title: 'Đơn hàng đã bị hủy do sạp bị khóa',
        message: cancelReason,
        entityType: 'order',
        entityId: order.id,
        metadata: { stall_id: stall.id, stall_code: stall.stall_code },
      });

      if (order.shopper_id) {
        notificationsToInsert.push({
          userId: order.shopper_id,
          type: 'order_cancelled_stall_locked',
          title: 'Đơn hàng được giao đã bị hủy',
          message: `Không tiếp tục mua/giao đơn hàng này. ${cancelReason}`,
          entityType: 'order',
          entityId: order.id,
          metadata: { stall_id: stall.id, stall_code: stall.stall_code },
        });
      }
    } else {
      // Đơn hỗn hợp (ví dụ C03 + B02) -> chỉ loại dòng thuộc sạp bị khóa, giữ nguyên B02 và delivery_fee, hoàn tiền phần loại nếu QR paid
      const removalReason = `Loại khỏi phần giao hàng do sạp ${stallLabel} bị khóa: ${lockReason}`;
      const removedNames = [];
      let removedSubtotalCents = 0n;
      for (const item of lockedActiveItems) {
        const markedRemoved = await stallRepository.markOrderItemRemovedStallLocked(
          item.id,
          removalReason,
          actorId,
          client
        );
        if (!markedRemoved) {
          continue;
        }
        removedNames.push(item.product_name);
        removedSubtotalCents += orderService.parseMoneyToCents(item.line_total);

        const restored = await restoreOrderItemStockOnce(
          item,
          'restore_item_removed_stall_locked',
          removalReason,
          actorId,
          client
        );
        if (restored) {
          restoredProducts.push({
            order_id: order.id,
            order_item_id: item.id,
            product_id: item.product_id,
            quantity: item.quantity,
            movement_type: 'restore_item_removed_stall_locked',
          });
        }
      }

      if (removedNames.length === 0) {
        continue;
      }

      if (typeof orderRepository.freezeOrderOriginalAmounts === 'function') {
        await orderRepository.freezeOrderOriginalAmounts(
          order.id,
          order.subtotal,
          order.total_amount,
          client
        );
      }

      const updatedTotals = await stallRepository.recalculateOrderTotalsFromActiveItems(order.id, client);
      const historyNote = `Đã loại ${removedNames.length} sản phẩm thuộc sạp bị khóa ${stallLabel} (${removedNames.join(', ')}). Các sản phẩm từ sạp khác vẫn tiếp tục giao; giữ nguyên phí giao hàng.`;

      await orderRepository.createOrderStatusHistory(
        {
          orderId: order.id,
          oldStatus: order.status,
          newStatus: order.status,
          changedBy: actorId,
          note: historyNote,
        },
        client
      );

      let createdRefund = null;
      if (isPaidQr && removedSubtotalCents > 0n && typeof orderRepository.createOrderRefund === 'function') {
        const existingRefunds =
          typeof orderRepository.findOrderRefundsByOrderId === 'function'
            ? await orderRepository.findOrderRefundsByOrderId(order.id, client)
            : [];
        const paidAmountCents = orderService.resolvePaidAmountCents(order);
        const existingRefundCents = orderService.sumNonCancelledRefundCents(existingRefunds);
        const maxAllowedCents = paidAmountCents - existingRefundCents;
        const partialRefundCents =
          removedSubtotalCents <= maxAllowedCents ? removedSubtotalCents : maxAllowedCents;
        if (partialRefundCents > 0n) {
          const refundAmount = orderService.formatCentsToDecimal(partialRefundCents);
          createdRefund = await orderRepository.createOrderRefund(
            {
              orderId: order.id,
              marketId: order.market_id,
              refundType: 'partial',
              triggerSource: 'stall_locked_partial',
              triggerStallId: stall.id,
              amount: refundAmount,
              idempotencyKey: `stall_lock_partial:${order.id}:${stall.id}`,
              reason: `Hoàn tiền ${removedNames.length} món không giao do khóa sạp ${stallLabel} (giữ nguyên phí đi chợ hộ): ${lockReason}`,
              createdBy: actorId,
            },
            client
          );
          if (createdRefund) {
            notificationsToInsert.push({
              userId: order.customer_id,
              type: 'order_refund_created',
              title: 'Đã ghi nhận hoàn tiền một phần',
              message: `Một phần món thuộc sạp ${stallLabel} đã bị loại. BQL đã tạo khoản chờ hoàn tiền thủ công ${createdRefund.amount} VND.`,
              entityType: 'order',
              entityId: order.id,
              metadata: {
                refund_id: createdRefund.id,
                amount: createdRefund.amount,
                refund_type: 'partial',
                trigger_source: 'stall_locked_partial',
                stall_id: stall.id,
              },
            });
            for (const adminId of activeAdminIds) {
              notificationsToInsert.push({
                userId: adminId,
                type: 'order_refund_created',
                title: 'Cần hoàn tiền một phần đơn QR',
                message: `Đơn ${order.id} bị loại món sạp ${stallLabel}; cần hoàn thủ công ${createdRefund.amount} VND.`,
                entityType: 'order',
                entityId: order.id,
                metadata: {
                  refund_id: createdRefund.id,
                  amount: createdRefund.amount,
                  refund_type: 'partial',
                  trigger_source: 'stall_locked_partial',
                  stall_id: stall.id,
                },
              });
            }
          }
        }
      }

      partiallyUpdatedOrders.push({
        order_id: order.id,
        status: order.status,
        removed_item_ids: lockedActiveItems.map((item) => item.id),
        remaining_active_item_count: otherActiveItems.length,
        subtotal: updatedTotals ? updatedTotals.subtotal : order.subtotal,
        delivery_fee: updatedTotals ? updatedTotals.delivery_fee : order.delivery_fee,
        total_amount: updatedTotals ? updatedTotals.total_amount : order.total_amount,
        refund_created: createdRefund !== null,
        refund_id: createdRefund ? createdRefund.id : null,
        refund_amount: createdRefund ? createdRefund.amount : null,
      });

      notificationsToInsert.push({
        userId: order.customer_id,
        type: 'order_item_removed_stall_locked',
        title: 'Một phần sản phẩm trong đơn không thể giao',
        message: historyNote,
        entityType: 'order',
        entityId: order.id,
        metadata: {
          stall_id: stall.id,
          stall_code: stall.stall_code,
          removed_item_ids: lockedActiveItems.map((item) => item.id),
        },
      });

      if (order.shopper_id) {
        notificationsToInsert.push({
          userId: order.shopper_id,
          type: 'order_item_removed_stall_locked',
          title: 'Cập nhật danh sách hàng cần mua',
          message: `Không lấy sản phẩm từ sạp ${stallLabel}. ${historyNote}`,
          entityType: 'order',
          entityId: order.id,
          metadata: {
            stall_id: stall.id,
            stall_code: stall.stall_code,
            removed_item_ids: lockedActiveItems.map((item) => item.id),
          },
        });
      }
    }
  }

  return {
    cancelledOrders,
    partiallyUpdatedOrders,
    requiresManualReviewOrders,
    restoredProducts,
    notificationsToInsert,
  };
}

// Lấy danh sách sạp công khai theo bộ lọc
async function getAllStalls({ marketId, areaId, status } = {}) {
  return stallRepository.findAll({ marketId, areaId, status });
}

// Lấy chi tiết một sạp theo ID
async function getStallById(id) {
  const stall = await stallRepository.findById(id);
  if (!stall) {
    throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
  }
  return stall;
}

// Tiểu thương xem danh sách sạp của mình kèm lý do khóa và yêu cầu mở khóa mới nhất
async function getMyStalls(merchantId) {
  await requireActiveMerchant(merchantId);
  return stallRepository.findMyStalls(merchantId);
}

// Admin khóa (approved -> locked, bắt buộc lý do) hoặc mở khóa (locked -> approved, xóa rejection_reason) trong transaction
async function updateStallStatus(actor, stallId, payload) {
  const admin = await requireActiveAdmin(actor);
  const targetStatus = typeof payload === 'string' ? payload : payload.status;
  const reason = typeof payload === 'object' && payload.reason ? payload.reason.trim() : null;
  const note = typeof payload === 'object' && payload.note ? payload.note.trim() : null;

  if (targetStatus === 'locked' && !reason) {
    throw createError('reason is required when locking a stall', 400, 'VALIDATION_ERROR');
  }

  return stallRepository.withTransaction(async (client) => {
    const marketId = await stallRepository.findMarketIdByStallId(stallId, client);
    if (!marketId) {
      throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
    }

    // Khóa theo thứ tự chợ -> sạp giống createOrder và approveProduct để chống deadlock
    await stallRepository.lockMarketForShare(marketId, client);
    const stall = await stallRepository.findByIdForUpdate(stallId, client);
    if (!stall) {
      throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
    }

    if (STALL_STATUS_TRANSITIONS[stall.status] !== targetStatus) {
      throw createError(
        `Cannot change stall status from ${stall.status} to ${targetStatus}`,
        409,
        'INVALID_STATUS_TRANSITION'
      );
    }

    if (targetStatus === 'locked') {
      const updated = await stallRepository.lockStallRow(stallId, reason, client);
      if (!updated) {
        throw createError('Stall status was changed by another request', 409, 'STATUS_CONFLICT');
      }

      await stallRepository.insertStallStatusHistory(
        {
          stallId: stall.id,
          marketId: stall.market_id,
          oldStatus: stall.status,
          newStatus: 'locked',
          action: 'lock',
          reason,
          changedBy: admin.id,
        },
        client
      );

      const orderImpact = await handleOrdersForLockedStall(stall, reason, admin.id, client);

      const allNotifications = [...orderImpact.notificationsToInsert];
      if (stall.owner_id) {
        allNotifications.push({
          userId: stall.owner_id,
          type: 'stall_locked',
          title: `Sạp ${stall.stall_code} đã bị khóa`,
          message: `Sạp "${stall.name}" (${stall.stall_code}) đã bị khóa. Lý do: ${reason}`,
          entityType: 'stall',
          entityId: stall.id,
          metadata: { stall_id: stall.id, stall_code: stall.stall_code, reason },
        });
      }

      if (allNotifications.length > 0) {
        await notificationRepository.createNotifications(allNotifications, client);
      }

      return {
        ...updated,
        affected_orders: {
          cancelled: orderImpact.cancelledOrders,
          partially_updated: orderImpact.partiallyUpdatedOrders,
          requires_manual_review: orderImpact.requiresManualReviewOrders,
        },
        restored_items_count: orderImpact.restoredProducts.length,
        notifications_saved_count: allNotifications.length,
        notification_channel: 'in_app_db',
        push_notification_enabled: false,
      };
    }

    // Mở khóa trực tiếp bởi Admin: xóa rejection_reason nhưng giữ nguyên merchant_violations
    const updated = await stallRepository.unlockStallRow(stallId, client);
    if (!updated) {
      throw createError('Stall status was changed by another request', 409, 'STATUS_CONFLICT');
    }

    await stallRepository.insertStallStatusHistory(
      {
        stallId: stall.id,
        marketId: stall.market_id,
        oldStatus: stall.status,
        newStatus: 'approved',
        action: 'unlock',
        reason: note || 'Admin mở khóa sạp',
        changedBy: admin.id,
      },
      client
    );

    let notificationsSavedCount = 0;
    if (stall.owner_id) {
      await notificationRepository.createNotification(
        {
          userId: stall.owner_id,
          type: 'stall_unlocked',
          title: `Sạp ${stall.stall_code} đã được mở khóa`,
          message: `Sạp "${stall.name}" (${stall.stall_code}) đã được mở khóa và hoạt động trở lại.`,
          entityType: 'stall',
          entityId: stall.id,
          metadata: { stall_id: stall.id, stall_code: stall.stall_code },
        },
        client
      );
      notificationsSavedCount = 1;
    }

    return {
      ...updated,
      notifications_saved_count: notificationsSavedCount,
      notification_channel: 'in_app_db',
      push_notification_enabled: false,
    };
  });
}

// Tiểu thương gửi yêu cầu mở khóa sạp đang bị khóa (kèm ảnh minh chứng tùy chọn trên Supabase Storage)
async function createUnlockRequest(merchantId, stallId, { explanation }, uploadedImage = null) {
  await requireActiveMerchant(merchantId);

  // Kiểm tra sơ bộ trước khi tải ảnh lên Storage để tránh rác file khi request không hợp lệ
  const preliminaryStall = await stallRepository.findById(stallId);
  if (!preliminaryStall) {
    throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
  }
  if (preliminaryStall.owner_id !== merchantId) {
    throw createError('You do not own this stall', 403, 'FORBIDDEN');
  }
  if (preliminaryStall.status !== 'locked') {
    throw createError('Only locked stalls can request unlocking', 409, 'STALL_NOT_LOCKED');
  }
  const existingPending = await stallUnlockRepository.findPendingByStallId(stallId);
  if (existingPending) {
    throw createError('A pending unlock request already exists for this stall', 409, 'UNLOCK_REQUEST_EXISTS');
  }

  let uploadedPath = null;
  let evidenceImageUrl = null;
  if (uploadedImage) {
    uploadedPath = `stall-unlock-requests/${stallId}/${randomUUID()}.${uploadedImage.extension}`;
    evidenceImageUrl = await storage.uploadObject(
      uploadedPath,
      uploadedImage.buffer,
      uploadedImage.mimeType
    );
  }

  let createdId;
  try {
    createdId = await stallRepository.withTransaction(async (client) => {
      const stall = await stallRepository.findByIdForUpdate(stallId, client);
      if (!stall) {
        throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
      }
      if (stall.owner_id !== merchantId) {
        throw createError('You do not own this stall', 403, 'FORBIDDEN');
      }
      if (stall.status !== 'locked') {
        throw createError('Only locked stalls can request unlocking', 409, 'STALL_NOT_LOCKED');
      }

      const pendingInTx = await stallUnlockRepository.findPendingByStallId(stallId, client);
      if (pendingInTx) {
        throw createError('A pending unlock request already exists for this stall', 409, 'UNLOCK_REQUEST_EXISTS');
      }

      const created = await stallUnlockRepository.createUnlockRequest(
        {
          stallId: stall.id,
          marketId: stall.market_id,
          merchantId,
          lockReasonSnapshot: stall.rejection_reason || null,
          explanation,
          evidenceImageUrl,
        },
        client
      );

      const adminIds = await notificationRepository.findActiveAdminIds(client);
      if (adminIds.length > 0) {
        await notificationRepository.createNotifications(
          adminIds.map((adminId) => ({
            userId: adminId,
            type: 'stall_unlock_request_submitted',
            title: `Yêu cầu mở khóa sạp ${stall.stall_code}`,
            message: `Tiểu thương đã gửi giải trình yêu cầu mở khóa sạp "${stall.name}" (${stall.stall_code}).`,
            entityType: 'stall_unlock_request',
            entityId: created.id,
            metadata: { stall_id: stall.id, stall_code: stall.stall_code },
          })),
          client
        );
      }

      return created.id;
    });
  } catch (error) {
    if (uploadedPath) {
      await storage.removeObject(uploadedPath).catch(() => {});
    }
    if (
      error &&
      error.code === '23505' &&
      String(error.constraint || '').includes('uq_stall_unlock_one_pending')
    ) {
      throw createError('A pending unlock request already exists for this stall', 409, 'UNLOCK_REQUEST_EXISTS');
    }
    throw error;
  }

  return stallUnlockRepository.findDetailById(createdId);
}

// Tiểu thương xem danh sách lịch sử yêu cầu mở khóa sạp của chính mình
async function getMyUnlockRequests(merchantId, { stallId, status, page, limit } = {}) {
  await requireActiveMerchant(merchantId);
  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await stallUnlockRepository.findAll({
    merchantId,
    stallId,
    status,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows,
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Tiểu thương xem chi tiết một yêu cầu mở khóa sạp thuộc quyền sở hữu của mình
async function getMyUnlockRequestById(merchantId, requestId) {
  await requireActiveMerchant(merchantId);
  const request = await stallUnlockRepository.findDetailById(requestId);
  if (!request) {
    throw createError('Unlock request not found', 404, 'UNLOCK_REQUEST_NOT_FOUND');
  }
  if (request.merchant_id !== merchantId) {
    throw createError('You do not have permission to view this unlock request', 403, 'FORBIDDEN');
  }
  return request;
}

// Admin xem danh sách yêu cầu mở khóa sạp có lọc và phân trang
async function listUnlockRequests(actor, { stallId, marketId, status, page, limit } = {}) {
  await requireActiveAdmin(actor);
  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await stallUnlockRepository.findAll({
    stallId,
    marketId,
    status,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows,
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Admin xem chi tiết một yêu cầu mở khóa sạp
async function getUnlockRequestById(actor, requestId) {
  await requireActiveAdmin(actor);
  const request = await stallUnlockRepository.findDetailById(requestId);
  if (!request) {
    throw createError('Unlock request not found', 404, 'UNLOCK_REQUEST_NOT_FOUND');
  }
  return request;
}

// Admin chấp thuận yêu cầu mở khóa trong transaction, mở khóa sạp và xóa rejection_reason (giữ lịch sử vi phạm)
async function approveUnlockRequest(actor, requestId, { note = null } = {}) {
  const admin = await requireActiveAdmin(actor);

  const updatedId = await stallRepository.withTransaction(async (client) => {
    const request = await stallUnlockRepository.findByIdForUpdate(requestId, client);
    if (!request) {
      throw createError('Unlock request not found', 404, 'UNLOCK_REQUEST_NOT_FOUND');
    }
    if (request.status !== 'pending') {
      throw createError(
        'Unlock request has already been processed',
        409,
        'UNLOCK_REQUEST_ALREADY_PROCESSED'
      );
    }

    const stall = await stallRepository.findByIdForUpdate(request.stall_id, client);
    if (!stall) {
      throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
    }
    if (stall.status !== 'locked') {
      throw createError(
        `Stall is no longer locked (current status: ${stall.status})`,
        409,
        'STALL_NOT_LOCKED'
      );
    }

    const updatedRequest = await stallUnlockRepository.updateDecision(
      request.id,
      { status: 'approved', adminNote: note, reviewedBy: admin.id },
      client
    );
    if (!updatedRequest) {
      throw createError(
        'Unlock request was processed by another admin',
        409,
        'UNLOCK_REQUEST_ALREADY_PROCESSED'
      );
    }

    const unlockedStall = await stallRepository.unlockStallRow(stall.id, client);
    if (!unlockedStall) {
      throw createError('Stall status was changed by another request', 409, 'STATUS_CONFLICT');
    }

    await stallRepository.insertStallStatusHistory(
      {
        stallId: stall.id,
        marketId: stall.market_id,
        oldStatus: 'locked',
        newStatus: 'approved',
        action: 'unlock_approved',
        reason: note || 'Admin chấp thuận yêu cầu mở khóa',
        unlockRequestId: request.id,
        changedBy: admin.id,
      },
      client
    );

    await notificationRepository.createNotification(
      {
        userId: request.merchant_id,
        type: 'stall_unlock_request_approved',
        title: `Yêu cầu mở khóa sạp ${stall.stall_code} được chấp thuận`,
        message: `Sạp "${stall.name}" (${stall.stall_code}) đã được mở khóa và có thể tiếp tục kinh doanh.`,
        entityType: 'stall_unlock_request',
        entityId: request.id,
        metadata: { stall_id: stall.id, stall_code: stall.stall_code },
      },
      client
    );

    return request.id;
  });

  return stallUnlockRepository.findDetailById(updatedId);
}

// Admin từ chối yêu cầu mở khóa (bắt buộc lý do, giữ sạp locked và giữ nguyên rejection_reason ban đầu)
async function rejectUnlockRequest(actor, requestId, { reason }) {
  const admin = await requireActiveAdmin(actor);

  const updatedId = await stallRepository.withTransaction(async (client) => {
    const request = await stallUnlockRepository.findByIdForUpdate(requestId, client);
    if (!request) {
      throw createError('Unlock request not found', 404, 'UNLOCK_REQUEST_NOT_FOUND');
    }
    if (request.status !== 'pending') {
      throw createError(
        'Unlock request has already been processed',
        409,
        'UNLOCK_REQUEST_ALREADY_PROCESSED'
      );
    }

    const stall = await stallRepository.findById(request.stall_id, client);
    const updatedRequest = await stallUnlockRepository.updateDecision(
      request.id,
      { status: 'rejected', adminNote: reason, reviewedBy: admin.id },
      client
    );
    if (!updatedRequest) {
      throw createError(
        'Unlock request was processed by another admin',
        409,
        'UNLOCK_REQUEST_ALREADY_PROCESSED'
      );
    }

    await notificationRepository.createNotification(
      {
        userId: request.merchant_id,
        type: 'stall_unlock_request_rejected',
        title: `Yêu cầu mở khóa sạp ${stall ? stall.stall_code : ''} bị từ chối`.trim(),
        message: `Yêu cầu mở khóa bị từ chối. Lý do: ${reason}. Sạp vẫn ở trạng thái bị khóa; bạn có thể khắc phục và gửi lại yêu cầu mới.`,
        entityType: 'stall_unlock_request',
        entityId: request.id,
        metadata: { stall_id: request.stall_id, reason },
      },
      client
    );

    return request.id;
  });

  return stallUnlockRepository.findDetailById(updatedId);
}

module.exports = {
  getAllStalls,
  getStallById,
  getMyStalls,
  updateStallStatus,
  createUnlockRequest,
  getMyUnlockRequests,
  getMyUnlockRequestById,
  listUnlockRequests,
  getUnlockRequestById,
  approveUnlockRequest,
  rejectUnlockRequest,
};
