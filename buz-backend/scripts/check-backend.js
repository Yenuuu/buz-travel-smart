// Purpose: Runs backend health checks for Prisma schema, trip freshness, and runtime compatibility.
const { spawnSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");

function collectJsFiles(target) {
  const fullPath = path.join(root, target);
  if (!fs.existsSync(fullPath)) return [];

  const stats = fs.statSync(fullPath);
  if (stats.isFile()) return fullPath.endsWith(".js") ? [fullPath] : [];

  return fs.readdirSync(fullPath, { withFileTypes: true }).flatMap((entry) => {
    const child = path.join(target, entry.name);
    return collectJsFiles(child);
  });
}

function run(command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    stdio: "inherit",
    shell: false,
  });

  if (result.error) {
    console.error(result.error.message);
    process.exit(1);
  }

  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

const jsFiles = [
  ...collectJsFiles("server.js"),
  ...collectJsFiles("src"),
  ...collectJsFiles("prisma"),
];

for (const file of jsFiles) {
  run(process.execPath, ["--check", file]);
}

const prismaCli = path.join(
  root,
  "node_modules",
  "prisma",
  "build",
  "index.js",
);

run(process.execPath, [prismaCli, "validate"]);

run(process.execPath, [
  "-e",
  [
    "const { ACTIVE_TRIP_GRACE_MS } = require('./src/utils/tripFreshness');",
    "const minimumGraceMs = 6 * 60 * 60 * 1000;",
    "if (ACTIVE_TRIP_GRACE_MS < minimumGraceMs) {",
    "  throw new Error(`Active trip grace window is too short: ${ACTIVE_TRIP_GRACE_MS}ms`);",
    "}",
    "console.log('Trip freshness guard check passed');",
  ].join(" "),
]);

run(process.execPath, [
  "-e",
  [
    "require('dotenv').config();",
    "const prisma = require('./src/utils/prisma');",
    "(async () => {",
    "  await prisma.user.findFirst({ select: { id: true, role: true, emailVerified: true } });",
    "  await prisma.otpCode.findFirst({ select: { id: true, purpose: true, attempts: true, usedAt: true } });",
    "  await prisma.bus.findFirst({ select: { id: true, type: true, status: true } });",
    "  await prisma.driver.findFirst({ select: { id: true, status: true, nicBackImageUrl: true, licenseBackImageUrl: true } });",
    "  await prisma.seatBooking.findFirst({ select: { id: true, paymentStatus: true, checkedInAt: true, bookingGroupId: true } });",
    "  console.log('Prisma runtime schema check passed');",
    "})().catch((error) => {",
    "  console.error(error);",
    "  process.exit(1);",
    "}).finally(async () => {",
    "  await prisma.$disconnect();",
    "});",
  ].join(" "),
]);
