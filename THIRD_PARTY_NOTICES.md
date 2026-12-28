# Third-party notices

## Aether

Click2Ray's optional experimental Android bridge builds the Aether command-line client from the upstream source repository:

- Project: https://github.com/patterniha/Aether
- Pinned source commit: `d58f9d568083129ce2c767c85054021eb3ee6a38`
- License declared by the upstream Aether Cargo package: **AGPL-3.0-only**
- Upstream source at the exact build revision: https://github.com/patterniha/Aether/tree/d58f9d568083129ce2c767c85054021eb3ee6a38

The Android executable is built from that source in GitHub Actions and packaged as `libaether.so` for the supported ABIs. The Click2Ray Java process supervisor and Flutter method-channel adapter are separate integration code. No PattNG application source or prebuilt PattNG binary is copied into Click2Ray.

Aether is experimental and disabled by default. Xray remains the default VPN engine. Before distributing an APK containing Aether, retain this notice and provide the corresponding Aether source and license materials in accordance with AGPL-3.0.

## OpenVPN Flutter engine

Click2Ray integrates the `openvpn_flutter` Flutter plugin for OpenVPN connectivity:

- Package: https://pub.dev/packages/openvpn_flutter
- Version constraint: `^2.0.2`
- License: **GPL-3.0**
- Android engine: ics-openvpn / OpenVPN 2.7.

The plugin and its bundled native engine remain subject to their upstream licenses. Distribution must include the corresponding license texts and comply with GPL-3.0 source and notice requirements.


## HTML5 parser

Click2Ray uses the Dart `html` package to parse VPN Gate's public HTML server table:

- Package: https://pub.dev/packages/html
- Version constraint: `^0.15.7`
- License: **MIT**
- Purpose: parse published server protocol metadata; it does not execute scripts or load remote resources.


## SoftEther Android engine

Click2Ray vendors the Android SoftEther VPN module during the Android build from an immutable upstream revision:

- Project: https://github.com/hoang-rio/SoftEther-Android-Module
- Pinned source commit: 7310cb8af751b0ce176615b6d9ed61d8c2d0826d
- License declared for original module code: **Apache-2.0**
- The module includes a native SoftEther protocol implementation and Android VpnService; its TCP and RUDP support remain subject to independent Click2Ray interoperability and device testing.
- OpenSSL source is fetched from the module's pinned Git submodule at src/main/cpp/openssl; the upstream README identifies OpenSSL 3.6.5 and Apache-2.0 licensing.
- The module also references SoftEtherVPN_Stable under Apache-2.0 as a protocol reference. The current Android CMake build compiles the module's own softether-core sources.

The pinned module and OpenSSL license texts must be retained with distributed source and binary releases. Click2Ray's integration bridge and build-preparation scripts are separate from the upstream module.
