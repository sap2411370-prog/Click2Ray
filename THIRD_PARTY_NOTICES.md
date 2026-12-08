# Third-party notices

## Aether

Click2Ray's optional experimental Android bridge builds the Aether command-line client from the upstream source repository:

- Project: https://github.com/patterniha/Aether
- Pinned source commit: `d58f9d568083129ce2c767c85054021eb3ee6a38`
- License declared by the upstream Aether Cargo package: **AGPL-3.0-only**
- Upstream source at the exact build revision: https://github.com/patterniha/Aether/tree/d58f9d568083129ce2c767c85054021eb3ee6a38

The Android executable is built from that source in GitHub Actions and packaged as `libaether.so` for the supported ABIs. The Click2Ray Java process supervisor and Flutter method-channel adapter are separate integration code. No PattNG application source or prebuilt PattNG binary is copied into Click2Ray.

Aether is experimental and disabled by default. Xray remains the default VPN engine. Before distributing an APK containing Aether, retain this notice and provide the corresponding Aether source and license materials in accordance with AGPL-3.0.
