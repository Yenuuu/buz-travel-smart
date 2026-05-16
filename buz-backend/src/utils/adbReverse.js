// Purpose: Helps physical Android devices reach the local backend during development.
const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawnSync } = require("child_process");

const DEFAULT_PORT = process.env.PORT || "3000";
const REFRESH_INTERVAL_MS = 5000;

function candidateAdbPaths() {
  const candidates = [];
  if (process.env.ADB_PATH) candidates.push(process.env.ADB_PATH);
  if (process.env.ANDROID_HOME) {
    candidates.push(
      path.join(process.env.ANDROID_HOME, "platform-tools", "adb.exe"),
    );
    candidates.push(
      path.join(process.env.ANDROID_HOME, "platform-tools", "adb"),
    );
  }
  if (process.env.ANDROID_SDK_ROOT) {
    candidates.push(
      path.join(process.env.ANDROID_SDK_ROOT, "platform-tools", "adb.exe"),
    );
    candidates.push(
      path.join(process.env.ANDROID_SDK_ROOT, "platform-tools", "adb"),
    );
  }
  if (process.env.LOCALAPPDATA) {
    candidates.push(
      path.join(
        process.env.LOCALAPPDATA,
        "Android",
        "Sdk",
        "platform-tools",
        "adb.exe",
      ),
    );
  }
  candidates.push("adb");
  return [...new Set(candidates)];
}

function runAdb(adbPath, args) {
  return spawnSync(adbPath, args, {
    encoding: "utf8",
    windowsHide: true,
    shell: false,
  });
}

function resolveAdbPath() {
  for (const adbPath of candidateAdbPaths()) {
    if (adbPath !== "adb" && !fs.existsSync(adbPath)) continue;
    const result = runAdb(adbPath, ["version"]);
    if (result.status === 0) return adbPath;
  }
  return null;
}

function hasConnectedDevice(adbPath) {
  const result = runAdb(adbPath, ["devices"]);
  if (result.status !== 0) return false;

  return result.stdout
    .split(/\r?\n/)
    .some((line) => /\tdevice$/.test(line.trim()));
}

function reverseExists(adbPath, port) {
  const result = runAdb(adbPath, ["reverse", "--list"]);
  if (result.status !== 0) return false;
  return result.stdout.includes(`tcp:${port} tcp:${port}`);
}

function ensureReverse(adbPath, port) {
  if (!hasConnectedDevice(adbPath)) return false;
  if (reverseExists(adbPath, port)) return true;

  const result = runAdb(adbPath, ["reverse", `tcp:${port}`, `tcp:${port}`]);
  return result.status === 0;
}

function startAdbReverseKeeper(port = DEFAULT_PORT) {
  if (process.env.ENABLE_ADB_REVERSE === "false") return;
  if (os.platform() !== "win32" && !process.env.ADB_PATH) return;

  const adbPath = resolveAdbPath();
  if (!adbPath) {
    console.log(
      "[dev] ADB not found; physical phone reverse tunnel not enabled.",
    );
    return;
  }

  let lastState = null;
  const refresh = () => {
    const ok = ensureReverse(adbPath, port);
    if (ok !== lastState) {
      console.log(
        ok
          ? `[dev] ADB reverse active: tcp:${port} -> tcp:${port}`
          : "[dev] Waiting for a connected Android device to enable ADB reverse...",
      );
      lastState = ok;
    }
  };

  refresh();
  const timer = setInterval(refresh, REFRESH_INTERVAL_MS);
  timer.unref?.();
}

module.exports = { startAdbReverseKeeper };
