// Purpose: Creates, throttles, and verifies OTP challenges for verification and password reset.
const argon2 = require("argon2");
const crypto = require("crypto");
const prisma = require("./prisma");

const OTP_EXPIRY_MINUTES = 10;
const OTP_MAX_ATTEMPTS = 5;
const OTP_RESEND_COOLDOWN_SECONDS = 60;

function generateOtpCode() {
  return crypto.randomInt(100000, 1000000).toString();
}

function otpExpiryDate(now = new Date()) {
  return new Date(now.getTime() + OTP_EXPIRY_MINUTES * 60 * 1000);
}

async function createOtp({ userId, email, purpose }) {
  const cooldownStart = new Date(
    Date.now() - OTP_RESEND_COOLDOWN_SECONDS * 1000,
  );
  const recentChallenge = await prisma.otpCode.findFirst({
    where: {
      userId,
      purpose,
      usedAt: null,
      expiresAt: { gt: new Date() },
      createdAt: { gte: cooldownStart },
    },
    orderBy: { createdAt: "desc" },
  });

  if (recentChallenge) {
    return { challenge: recentChallenge, code: null, throttled: true };
  }

  const code = generateOtpCode();
  const codeHash = await argon2.hash(code);

  await prisma.otpCode.updateMany({
    where: {
      userId,
      purpose,
      usedAt: null,
    },
    data: { usedAt: new Date() },
  });

  const challenge = await prisma.otpCode.create({
    data: {
      userId,
      email,
      purpose,
      codeHash,
      expiresAt: otpExpiryDate(),
    },
  });

  return { challenge, code, throttled: false };
}

async function verifyOtp({ email, purpose, code }) {
  const challenge = await prisma.otpCode.findFirst({
    where: {
      email,
      purpose,
      usedAt: null,
      expiresAt: { gt: new Date() },
    },
    orderBy: { createdAt: "desc" },
    include: { user: true },
  });

  if (!challenge) {
    return { error: "OTP is invalid or expired" };
  }

  if (challenge.attempts >= OTP_MAX_ATTEMPTS) {
    await prisma.otpCode.update({
      where: { id: challenge.id },
      data: { usedAt: new Date() },
    });
    return { error: "Too many OTP attempts. Please request a new code." };
  }

  const valid = await argon2.verify(challenge.codeHash, code);
  if (!valid) {
    await prisma.otpCode.update({
      where: { id: challenge.id },
      data: { attempts: { increment: 1 } },
    });
    return { error: "Incorrect OTP code" };
  }

  await prisma.otpCode.update({
    where: { id: challenge.id },
    data: { usedAt: new Date() },
  });

  return { challenge };
}

module.exports = {
  OTP_EXPIRY_MINUTES,
  OTP_MAX_ATTEMPTS,
  OTP_RESEND_COOLDOWN_SECONDS,
  createOtp,
  verifyOtp,
};
