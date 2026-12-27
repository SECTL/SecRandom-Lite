String groupDisplayName(String group) {
  final trimmed = group.trim();
  return trimmed.isEmpty ? '未分组' : trimmed;
}
