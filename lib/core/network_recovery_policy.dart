class NetworkRecoveryPolicy {
  const NetworkRecoveryPolicy._();

  static bool shouldRememberOutage({
    required bool sessionRecoveryArmed,
    required bool tunnelConnected,
    required bool manualDisconnectRequested,
  }) {
    return !manualDisconnectRequested &&
        (sessionRecoveryArmed || tunnelConnected);
  }

  static bool shouldRecover({
    required String previousSignature,
    required String nextSignature,
    required bool outageObserved,
    required bool tunnelConnected,
    required bool autoReconnectEnabled,
    required bool manualDisconnectRequested,
    required bool recoveryInProgress,
    required bool openVpnOwnsTunnel,
  }) {
    if (openVpnOwnsTunnel || !tunnelConnected || !autoReconnectEnabled ||
        manualDisconnectRequested || recoveryInProgress) {
      return false;
    }
    if (nextSignature.isEmpty) return false;
    final sameNetwork = previousSignature == nextSignature;
    return outageObserved || (!sameNetwork && previousSignature.isNotEmpty);
  }
}
