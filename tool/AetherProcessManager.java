package dev.amirzr.flutter_v2ray_client;

import android.content.Context;
import android.content.res.AssetManager;
import android.os.Build;
import android.util.Log;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.List;

/**
 * Experimental Aether SOCKS5 process owner.
 *
 * The VPN service excludes Click2Ray's own UID from the TUN. Aether therefore
 * dials the physical network directly while Xray sends user traffic to this
 * loopback SOCKS5 listener. This avoids routing Aether back into itself.
 */
public final class AetherProcessManager {
    private static final String TAG = "Click2RayAether";
    private static final int SOCKS_PORT = 1819;
    private static final long START_TIMEOUT_MS = 180000L;
    private static volatile AetherProcessManager instance;

    private final Context context;
    private volatile Process process;
    private final StringBuilder outputBuffer = new StringBuilder();

    private AetherProcessManager(Context context) {
        this.context = context.getApplicationContext();
    }

    public static AetherProcessManager getInstance(Context context) {
        if (instance == null) {
            synchronized (AetherProcessManager.class) {
                if (instance == null) instance = new AetherProcessManager(context);
            }
        }
        return instance;
    }

    public synchronized boolean start(boolean ipv6Enabled) throws Exception {
        return start(ipv6Enabled, false);
    }

    public synchronized boolean start(boolean ipv6Enabled, boolean psiphonEnabled) throws Exception {
        if (Build.VERSION.SDK_INT < 29) {
            throw new IllegalStateException("Aether experimental backend requires Android 10 or later; Xray remains available.");
        }
        if (process != null && isAlive(process) && isSocksReady()) return true;
        stop();

        File binary = new File(context.getApplicationInfo().nativeLibraryDir, "libaether.so");
        if (!binary.isFile() || !binary.canExecute()) {
            throw new IllegalStateException("Aether binary is missing or not executable for this device ABI");
        }

        File workDir = new File(context.getFilesDir(), "click2ray-aether");
        if (!workDir.exists() && !workDir.mkdirs()) {
            throw new IllegalStateException("Cannot create Aether private working directory");
        }
        File config = new File(workDir, "aether.toml");
        File psiphonBinary = null;
        if (psiphonEnabled) {
            psiphonBinary = installPsiphonAsset(workDir);
        }

        List<String> command = new ArrayList<>();
        command.add(binary.getAbsolutePath());
        command.add("--masque");
        command.add("--scan");
        command.add("balanced");
        command.add("--h2");
        command.add("--fragment");
        if (ipv6Enabled) {
            command.add("--dual");
        } else {
            command.add("-4");
        }
        command.add("--quick-reconnect");
        command.add("--bind");
        command.add("127.0.0.1:" + SOCKS_PORT);
        command.add("--log-level");
        command.add("info");

        ProcessBuilder builder = new ProcessBuilder(command)
                .directory(workDir)
                .redirectErrorStream(true);
        builder.environment().put("HOME", workDir.getAbsolutePath());
        builder.environment().put("TMPDIR", context.getCacheDir().getAbsolutePath());
        builder.environment().put("AETHER_CONFIG", config.getAbsolutePath());
        builder.environment().put("AETHER_MASQUE_CONFIG", new File(workDir, "aether-masque.toml").getAbsolutePath());
        builder.environment().put("AETHER_WG_CONFIG", new File(workDir, "aether-wg.toml").getAbsolutePath());
        builder.environment().put("AETHER_LOG_LEVEL", "info");
        builder.environment().put("RUST_LOG", "info,aether=info");
        if (psiphonEnabled) {
            builder.environment().put("AETHER_PSIPHON", "only");
            builder.environment().put("AETHER_PSIPHON_BIN", psiphonBinary.getAbsolutePath());
            builder.environment().put("AETHER_PSIPHON_READY_SECS", "150");
            builder.environment().put("AETHER_PSIPHON_DIR", new File(workDir, "psiphon-state").getAbsolutePath());
        } else {
            builder.environment().put("AETHER_PSIPHON", "off");
        }

        Process started = builder.start();
        process = started;
        synchronized (outputBuffer) { outputBuffer.setLength(0); }
        Thread outputReader = new Thread(() -> readOutput(started), "click2ray-aether-log");
        outputReader.setDaemon(true);
        outputReader.start();

        long deadline = System.currentTimeMillis() + START_TIMEOUT_MS;
        while (System.currentTimeMillis() < deadline) {
            if (!isAlive(started)) {
                int code;
                try { code = started.exitValue(); } catch (Exception ignored) { code = -1; }
                process = null;
                throw new IllegalStateException("Aether exited during startup (code " + code + "): " + getLastOutput());
            }
            if (isSocksListening() && isSocksReady()) return true;
            Thread.sleep(400L);
        }
        stop();
        throw new IllegalStateException("Aether SOCKS5 listener did not become ready: " + getLastOutput());
    }

    private File installPsiphonAsset(File workDir) throws Exception {
        String abi = null;
        for (String supported : Build.SUPPORTED_ABIS) {
            if ("arm64-v8a".equals(supported) || "armeabi-v7a".equals(supported) || "x86_64".equals(supported)) {
                abi = supported;
                break;
            }
        }
        if (abi == null) throw new IllegalStateException("No supported Psiphon binary for this Android ABI");
        File ptDir = new File(workDir, "pt");
        if (!ptDir.exists() && !ptDir.mkdirs()) throw new IllegalStateException("Cannot create private Psiphon directory");
        File target = new File(ptDir, "psiphon-tunnel-core");
        String asset = "click2ray/psiphon/" + abi + "/psiphon-tunnel-core";
        try (InputStream input = context.getAssets().open(asset);
             FileOutputStream output = new FileOutputStream(target, false)) {
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            output.getFD().sync();
        } catch (Exception error) {
            throw new IllegalStateException("Psiphon executable asset is missing for " + abi, error);
        }
        if (!target.setExecutable(true, true) || !target.canExecute()) {
            throw new IllegalStateException("Android refused to mark the private Psiphon executable");
        }
        return target;
    }

    private void readOutput(Process owner) {
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(owner.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                String safeLine = line.length() > 700 ? line.substring(0, 700) : line;
                synchronized (outputBuffer) {
                    if (outputBuffer.length() > 7000) outputBuffer.delete(0, outputBuffer.length() - 5000);
                    outputBuffer.append(safeLine).append('\n');
                }
                Log.i(TAG, safeLine);
            }
        } catch (Exception e) {
            Log.w(TAG, "Aether output stream closed", e);
        }
    }

    private boolean isSocksListening() {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress("127.0.0.1", SOCKS_PORT), 700);
            return true;
        } catch (Exception ignored) {
            return false;
        }
    }

    private volatile String lastProbeError = "SOCKS5 readiness probe has not completed";

    private boolean isSocksReady() {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress("127.0.0.1", SOCKS_PORT), 1200);
            socket.setSoTimeout(2500);
            socket.getOutputStream().write(new byte[] {0x05, 0x01, 0x00});
            byte[] greeting = new byte[2];
            readFully(socket, greeting);
            if (greeting[0] != 0x05 || greeting[1] != 0x00) {
                lastProbeError = "SOCKS5 greeting rejected (version=" +
                        (greeting[0] & 0xff) + ", method=" + (greeting[1] & 0xff) + ")";
                return false;
            }
            socket.getOutputStream().write(new byte[] {
                0x05, 0x01, 0x00, 0x03, 0x0b,
                'e', 'x', 'a', 'm', 'p', 'l', 'e', '.', 'c', 'o', 'm',
                0x01, (byte) 0xbb
            });
            byte[] connectReply = new byte[4];
            readFully(socket, connectReply);
            if (connectReply[0] != 0x05) {
                lastProbeError = "Invalid SOCKS5 CONNECT reply version: " + (connectReply[0] & 0xff);
                return false;
            }
            if (connectReply[1] != 0x00) {
                lastProbeError = "SOCKS5 CONNECT to example.com:443 failed (reply=" +
                        (connectReply[1] & 0xff) + ")";
                return false;
            }
            lastProbeError = "SOCKS5 CONNECT to example.com:443 succeeded";
            return true;
        } catch (Exception error) {
            lastProbeError = "SOCKS5 readiness probe failed: " +
                    error.getClass().getSimpleName() + ": " + error.getMessage();
            return false;
        }
    }

    private static void readFully(Socket socket, byte[] target) throws Exception {
        int offset = 0;
        while (offset < target.length) {
            int count = socket.getInputStream().read(target, offset, target.length - offset);
            if (count < 0) throw new IllegalStateException("Unexpected end of SOCKS5 reply");
            offset += count;
        }
    }

    public synchronized boolean isRunning() {
        return process != null && isAlive(process);
    }

    public synchronized void stop() {
        Process current = process;
        process = null;
        if (current == null) return;
        try {
            current.destroy();
            if (!waitUntilExit(current, 4000L)) {
                current.destroyForcibly();
                waitUntilExit(current, 2000L);
            }
        } catch (Exception e) {
            try { current.destroyForcibly(); } catch (Exception ignored) {}
            Log.w(TAG, "Aether shutdown required force", e);
        }
    }

    private static boolean isAlive(Process candidate) {
        try { candidate.exitValue(); return false; }
        catch (IllegalThreadStateException stillRunning) { return true; }
    }

    private static boolean waitUntilExit(Process candidate, long timeoutMs) {
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            if (!isAlive(candidate)) return true;
            try { Thread.sleep(100L); } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return false;
            }
        }
        return !isAlive(candidate);
    }

    public String getLastOutput() {
        String processOutput;
        synchronized (outputBuffer) { processOutput = outputBuffer.toString(); }
        return processOutput + "\n[SOCKS5 readiness] " + lastProbeError;
    }
}