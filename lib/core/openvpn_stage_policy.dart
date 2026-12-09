/// Pure policy for translating OpenVPN stages into app-level tunnel state.
///
/// OpenVPN may temporarily report reconnect/no_network/paused while an
/// established tunnel is recovering. Those states must not make the app start
/// a second VPN engine on top of the still-running OpenVPN service.
class OpenVpnStagePolicy {
  const OpenVpnStagePolicy._();

  static String nameOf(Object stage) =>
      stage.toString().split('.').last.toLowerCase();

  static bool isRecovering(Object stage) =>
      const {'reconnect', 'no_network', 'paused'}.contains(nameOf(stage));

  /// Terminal failures also release engine ownership; some plugin versions
  /// report these without first emitting a separate disconnected stage.
  static bool isTerminal(Object stage) =>
      const {'disconnected', 'error', 'auth_failed', 'denied'}.contains(nameOf(stage));

  /// Only an explicit disconnected stage proves that Android's VPN slot has
  /// been released. Error/auth stages require a confirmed stop handshake.
  static bool isDefinitelyStopped(Object stage) =>
      nameOf(stage) == 'disconnected';

  static bool keepsEstablishedTunnel({
    required bool wasConnected,
    required bool stageIsConnected,
    required Object stage,
    bool wasRecovering = false,
    bool stageIsConnecting = false,
  }) =>
      stageIsConnected ||
      (wasConnected &&
          (isRecovering(stage) || (wasRecovering && stageIsConnecting)));
}
