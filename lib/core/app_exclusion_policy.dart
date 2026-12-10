/// Keeps the VPN client itself inside the tunnel so in-app traffic probes
/// observe the VPN route rather than silently using the direct network.
Set<String> safeVpnExcludedApps(Iterable<String> excludedApps, String ownPackageName) {
  final ownPackage = ownPackageName.trim();
  return excludedApps
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty && name != ownPackage)
      .toSet();
}
