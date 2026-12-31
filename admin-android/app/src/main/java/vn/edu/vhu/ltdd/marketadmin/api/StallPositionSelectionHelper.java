package vn.edu.vhu.ltdd.marketadmin.api;

import androidx.annotation.Nullable;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Logic phân loại ô sạp trống trên sơ đồ theo chợ/khu, xây dựng lưới 4 cột A/B/C/D,
 * tạo body duyệt tương thích hồ sơ cũ/mới và diễn giải lỗi xung đột từ backend.
 * Tách thuần Java để kiểm thử đơn vị độc lập với Android UI.
 */
public final class StallPositionSelectionHelper {

    private static final Pattern MA_SAP_PATTERN = Pattern.compile("^([A-Za-z]+)[-\\s]*(\\d+)");

    public enum SlotState {
        PLACEHOLDER,
        SELECTABLE_VACANT,
        RESERVED_PENDING,
        OCCUPIED_APPROVED,
        LOCKED,
        REJECTED,
        OTHER_AREA
    }

    public static final class MapSlotItem {
        @Nullable
        public final ApiModels.Stall stall;
        public final String columnKey;
        public final String code;
        public final String areaName;
        public final SlotState state;
        public final boolean selectable;
        public final String subtitle;

        public MapSlotItem(@Nullable ApiModels.Stall stall,
                           String columnKey,
                           String code,
                           String areaName,
                           SlotState state,
                           boolean selectable,
                           String subtitle) {
            this.stall = stall;
            this.columnKey = columnKey;
            this.code = code;
            this.areaName = areaName;
            this.state = state;
            this.selectable = selectable;
            this.subtitle = subtitle;
        }
    }

    public static final class MapGridResult {
        public final List<String> columnKeys;
        public final Map<String, String> columnAreaNames;
        public final List<MapSlotItem> cells;
        public final int columnCount;
        public final int selectableCount;

        public MapGridResult(List<String> columnKeys,
                             Map<String, String> columnAreaNames,
                             List<MapSlotItem> cells,
                             int columnCount,
                             int selectableCount) {
            this.columnKeys = Collections.unmodifiableList(columnKeys);
            this.columnAreaNames = Collections.unmodifiableMap(columnAreaNames);
            this.cells = Collections.unmodifiableList(cells);
            this.columnCount = columnCount;
            this.selectableCount = selectableCount;
        }
    }

    private StallPositionSelectionHelper() {
    }

    public static String normalizeId(@Nullable String raw) {
        return raw == null ? "" : raw.trim().toLowerCase(Locale.ROOT);
    }

    public static boolean isBlank(@Nullable String raw) {
        return raw == null || raw.trim().isEmpty();
    }

    public static Set<String> collectPendingStallIds(
            @Nullable List<ApiModels.StallApplication> pendingApplications,
            @Nullable String excludeApplicationId) {
        Set<String> result = new HashSet<>();
        if (pendingApplications == null) return result;
        String excluded = normalizeId(excludeApplicationId);
        for (ApiModels.StallApplication app : pendingApplications) {
            if (app == null || isBlank(app.stallId)) continue;
            String appStatus = normalizeId(app.status);
            if (!appStatus.isEmpty() && !"pending".equals(appStatus)) continue;
            String appId = normalizeId(app.id);
            if (!excluded.isEmpty() && excluded.equals(appId)) continue;
            result.add(normalizeId(app.stallId));
        }
        return result;
    }

    @Nullable
    public static SlotState classifySlot(@Nullable ApiModels.Stall stall,
                                         @Nullable String targetMarketId,
                                         @Nullable String targetAreaId,
                                         @Nullable Set<String> otherPendingStallIds) {
        if (stall == null || isBlank(stall.id)) return null;
        String normTargetMarket = normalizeId(targetMarketId);
        if (!normTargetMarket.isEmpty() && !normTargetMarket.equals(normalizeId(stall.marketId))) {
            return null;
        }

        String normTargetArea = normalizeId(targetAreaId);
        if (!normTargetArea.isEmpty() && !normTargetArea.equals(normalizeId(stall.areaId))) {
            return SlotState.OTHER_AREA;
        }

        String status = normalizeId(stall.status);
        if ("locked".equals(status)) {
            return SlotState.LOCKED;
        }
        if ("rejected".equals(status)) {
            return SlotState.REJECTED;
        }
        if ("approved".equals(status) || "active".equals(status) || !isBlank(stall.ownerId)) {
            return SlotState.OCCUPIED_APPROVED;
        }
        if ("pending".equals(status)) {
            if (otherPendingStallIds != null && otherPendingStallIds.contains(normalizeId(stall.id))) {
                return SlotState.RESERVED_PENDING;
            }
            return SlotState.SELECTABLE_VACANT;
        }
        return SlotState.OCCUPIED_APPROVED;
    }

    public static String subtitleForState(SlotState state, @Nullable ApiModels.Stall stall) {
        switch (state) {
            case SELECTABLE_VACANT:
                return "Trống";
            case RESERVED_PENDING:
                return "Có hồ sơ";
            case LOCKED:
                return "Đang khóa";
            case REJECTED:
                return "Từ chối";
            case OTHER_AREA:
                return "Khác khu";
            case OCCUPIED_APPROVED:
                if (stall != null && !isBlank(stall.ownerName)) {
                    return stall.ownerName.trim();
                }
                return "Đã thuê";
            case PLACEHOLDER:
            default:
                return "";
        }
    }

    public static MapGridResult buildMapGrid(@Nullable List<ApiModels.Stall> stalls,
                                             @Nullable Map<String, String> areaNames,
                                             @Nullable String targetMarketId,
                                             @Nullable String targetAreaId,
                                             @Nullable Set<String> otherPendingStallIds) {
        Map<String, List<MapSlotItem>> byColumn = new LinkedHashMap<>();
        byColumn.put("A", new ArrayList<>());
        byColumn.put("B", new ArrayList<>());
        byColumn.put("C", new ArrayList<>());
        byColumn.put("D", new ArrayList<>());

        Map<String, String> colAreaNames = new HashMap<>();
        int selectableCount = 0;

        if (stalls != null) {
            for (ApiModels.Stall st : stalls) {
                SlotState state = classifySlot(st, targetMarketId, targetAreaId, otherPendingStallIds);
                if (state == null) continue;

                String code = !isBlank(st.stallCode) ? st.stallCode.trim() : st.id.trim();
                String col = extractColumnPrefix(code);
                if (col.isEmpty()) col = "D";

                String areaName = resolveAreaName(areaNames, st.areaId);
                if (!areaName.isEmpty() && !colAreaNames.containsKey(col)) {
                    colAreaNames.put(col, areaName);
                }

                boolean selectable = (state == SlotState.SELECTABLE_VACANT);
                if (selectable) selectableCount++;

                List<MapSlotItem> colList = byColumn.get(col);
                if (colList == null) {
                    colList = new ArrayList<>();
                    byColumn.put(col, colList);
                }
                colList.add(new MapSlotItem(
                        st,
                        col,
                        code,
                        areaName,
                        state,
                        selectable,
                        subtitleForState(state, st)
                ));
            }
        }

        int rowCount = 0;
        for (List<MapSlotItem> colList : byColumn.values()) {
            colList.sort((a, b) -> {
                int cmpNum = Integer.compare(extractSlotNumber(a.code), extractSlotNumber(b.code));
                if (cmpNum != 0) return cmpNum;
                return a.code.compareToIgnoreCase(b.code);
            });
            if (colList.size() > rowCount) {
                rowCount = colList.size();
            }
        }
        if (rowCount == 0) rowCount = 1;

        List<String> columnKeys = new ArrayList<>(byColumn.keySet());
        int columnCount = Math.max(4, columnKeys.size());
        List<MapSlotItem> cells = new ArrayList<>(rowCount * columnCount);

        for (int r = 0; r < rowCount; r++) {
            for (int c = 0; c < columnCount; c++) {
                String colKey = c < columnKeys.size() ? columnKeys.get(c) : "";
                List<MapSlotItem> colList = byColumn.get(colKey);
                if (colList != null && r < colList.size()) {
                    cells.add(colList.get(r));
                } else {
                    cells.add(new MapSlotItem(
                            null, colKey, "", "", SlotState.PLACEHOLDER, false, ""
                    ));
                }
            }
        }

        return new MapGridResult(columnKeys, colAreaNames, cells, columnCount, selectableCount);
    }

    public static Map<String, String> buildApproveBody(@Nullable String applicationStallId,
                                                       @Nullable String selectedVacantStallId) {
        if (!isBlank(selectedVacantStallId)) {
            return Collections.singletonMap("stallId", selectedVacantStallId.trim());
        }
        if (!isBlank(applicationStallId)) {
            return Collections.emptyMap();
        }
        throw new IllegalArgumentException(
                "Hồ sơ chưa có vị trí sạp. Vui lòng chọn một ô sạp trống trên sơ đồ trước khi duyệt."
        );
    }

    public static boolean shouldRefreshAfterApproveFailure(int httpCode) {
        return httpCode == 409 || httpCode == 404 || httpCode == 400;
    }

    public static boolean isApplicationAlreadyProcessed(int httpCode, @Nullable String rawErrorBody) {
        if (httpCode != 409 || rawErrorBody == null) return false;
        String lower = rawErrorBody.toLowerCase(Locale.ROOT);
        return lower.contains("already been processed") || lower.contains("application_processed");
    }

    public static String parseApproveErrorMessage(int httpCode, @Nullable String rawErrorBody) {
        String lower = rawErrorBody == null ? "" : rawErrorBody.toLowerCase(Locale.ROOT);
        if (httpCode == 409) {
            if (lower.contains("already been processed") || lower.contains("application_processed")) {
                return "Hồ sơ này đã được xử lý trước đó. Đang làm mới danh sách.";
            }
            if (lower.contains("pending application") || lower.contains("stall_position_taken")) {
                return "Ô sạp này đang có hồ sơ chờ duyệt khác. Đang làm mới sơ đồ.";
            }
            if (lower.contains("maximum of 2 stalls") || lower.contains("stall_limit_reached")) {
                return "Tiểu thương đã đạt giới hạn tối đa 2 sạp tại chợ này.";
            }
            return "Ô sạp vừa được gán hoặc không còn trống. Đang làm mới sơ đồ và danh sách.";
        }
        if (httpCode == 400) {
            if (lower.contains("does not belong") || lower.contains("stall_location_mismatch")) {
                return "Ô sạp đã chọn không thuộc đúng chợ hoặc khu vực của hồ sơ.";
            }
            if (lower.contains("required") || lower.contains("stall_position_required")) {
                return "Hồ sơ chưa có vị trí sạp. Vui lòng chọn một ô sạp trống trên sơ đồ.";
            }
            return "Dữ liệu duyệt hồ sơ chưa hợp lệ (400).";
        }
        if (httpCode == 404) {
            return "Không tìm thấy hồ sơ hoặc ô sạp trên máy chủ. Đang làm mới.";
        }
        if (httpCode == 403) {
            return "Tài khoản không có quyền duyệt hồ sơ này (403).";
        }
        return "Duyệt hồ sơ thất bại (" + httpCode + "). Vui lòng thử lại.";
    }

    static String extractColumnPrefix(String code) {
        if (isBlank(code)) return "";
        Matcher m = MA_SAP_PATTERN.matcher(code.trim());
        if (m.find()) {
            return m.group(1).toUpperCase(Locale.ROOT);
        }
        return "";
    }

    static int extractSlotNumber(String code) {
        if (isBlank(code)) return Integer.MAX_VALUE;
        Matcher m = MA_SAP_PATTERN.matcher(code.trim());
        if (m.find()) {
            try {
                return Integer.parseInt(m.group(2));
            } catch (NumberFormatException ignored) {
                return Integer.MAX_VALUE;
            }
        }
        return Integer.MAX_VALUE;
    }

    private static String resolveAreaName(@Nullable Map<String, String> areaNames, @Nullable String areaId) {
        if (areaNames == null || isBlank(areaId)) return "";
        String direct = areaNames.get(areaId.trim());
        if (!isBlank(direct)) return direct.trim();
        String lower = areaNames.get(normalizeId(areaId));
        return isBlank(lower) ? "" : lower.trim();
    }
}
