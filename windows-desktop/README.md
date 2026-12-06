# Click2Ray Desktop (Windows x64)

Target OS: Windows 7 SP1 x64, Windows 10 x64, Windows 11 x64.
UI: WPF / .NET Framework 4.8.

This is the initial desktop scaffold: modern dashboard, server list, subscription retrieval (two configured feeds; second capped at 100 entries), and manual text-file import.

**Not a functional VPN release yet.** The Xray runtime packaging, VLESS/VMess/Trojan/Shadowsocks URI-to-Xray JSON conversion, latency measurement, system proxy lifecycle, and Windows 7/10/11 runtime validation remain to be implemented before claiming working connections.

Build with Visual Studio Build Tools / MSBuild targeting .NET Framework 4.8:
`msbuild windows-desktop/Click2Ray.Desktop.csproj /p:Configuration=Release`
