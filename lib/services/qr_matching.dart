String? normalizeQrPayload(String? payload) {
  final value = payload?.trim();
  return value == null || value.isEmpty ? null : value;
}

bool qrPayloadsMatch(String? scanned, String? target) {
  final normalizedScanned = normalizeQrPayload(scanned);
  final normalizedTarget = normalizeQrPayload(target);
  return normalizedScanned != null &&
      normalizedTarget != null &&
      normalizedScanned == normalizedTarget;
}
