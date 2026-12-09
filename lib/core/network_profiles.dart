/// User-selected carrier profile; no SIM/phone-state permission is needed.
enum CarrierProfile {
  unknown(0, 'اپراتور مشخص نشده'), hamrahAval(1, 'همراه اول'),
  irancell(2, 'ایرانسل'), rightel(3, 'رایتل'),
  fixedInternet(4, 'اینترنت ثابت'), other(5, 'سایر');
  const CarrierProfile(this.code, this.label);
  final int code; final String label;
  static CarrierProfile fromCode(int? code) => CarrierProfile.values.firstWhere(
    (item) => item.code == code, orElse: () => CarrierProfile.unknown);
}

class NetworkProfile {
  const NetworkProfile({required this.carrier, required this.accessType});
  final CarrierProfile carrier;
  /// 0 unknown, 1 mobile, 2 Wi-Fi, 3 Ethernet.
  final int accessType;
  String get accessLabel => switch (accessType) {
    1 => 'اینترنت همراه', 2 => 'Wi-Fi', 3 => 'Ethernet', _ => 'شبکه نامشخص'};
  String get storageKey => '${carrier.code}:$accessType';
  String get label => '${carrier.label} · $accessLabel';
  static NetworkProfile fromStorageKey(String? value) {
    final parts = (value ?? '').split(':');
    return NetworkProfile(
      carrier: CarrierProfile.fromCode(parts.isEmpty ? null : int.tryParse(parts[0])),
      accessType: (parts.length < 2 ? 0 : (int.tryParse(parts[1]) ?? 0)).clamp(0, 3).toInt());
  }
}
