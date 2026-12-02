import 'package:fl_clash/models/models.dart';

import 'ai_dual_track.dart';

/// Returns the default set of proxy group names shown in the dashboard top bar:
/// all AI dual-track groups present in [groups] plus the subscription's first
/// non-AI strategy group.
Set<String> defaultDashboardProxyGroupNames(List<Group> groups) {
  final defaults = <String>{};
  var pickedAirportPrimary = false;
  for (final group in groups) {
    if (aiDualTrackGroupNames.contains(group.name)) {
      defaults.add(group.name);
      continue;
    }
    if (!pickedAirportPrimary && group.name.toUpperCase() != 'GLOBAL') {
      defaults.add(group.name);
      pickedAirportPrimary = true;
    }
  }
  if (defaults.isEmpty && groups.isNotEmpty) {
    defaults.add(groups.first.name);
  }
  return defaults;
}

List<Group> filterDashboardProxyGroups(
  List<Group> groups,
  List<String>? selectedNames,
) {
  final selected =
      selectedNames?.toSet() ?? defaultDashboardProxyGroupNames(groups);
  return [
    for (final group in groups)
      if (selected.contains(group.name)) group,
  ];
}

bool isDashboardProxyGroupSelected(
  List<Group> groups,
  List<String>? selectedNames,
  String groupName,
) {
  if (selectedNames != null) {
    return selectedNames.contains(groupName);
  }
  return defaultDashboardProxyGroupNames(groups).contains(groupName);
}

/// Toggles [groupName] in the profile's dashboard top-bar selection.
///
/// Returns `null` when the resulting selection matches
/// [defaultDashboardProxyGroupNames], allowing callers to clear the override
/// so future default AI groups remain tracked automatically.
List<String>? toggleDashboardProxyGroupNames(
  List<Group> groups,
  List<String>? currentSelectedNames,
  String groupName,
) {
  final defaults = defaultDashboardProxyGroupNames(groups);
  final selected = currentSelectedNames != null
      ? currentSelectedNames.toSet()
      : Set<String>.of(defaults);
  if (!selected.remove(groupName)) {
    selected.add(groupName);
  }
  if (selected.length == defaults.length && selected.containsAll(defaults)) {
    return null;
  }
  final groupNames = {for (final group in groups) group.name};
  return [
    for (final group in groups)
      if (selected.contains(group.name)) group.name,
    for (final name in selected)
      if (!groupNames.contains(name)) name,
  ];
}
