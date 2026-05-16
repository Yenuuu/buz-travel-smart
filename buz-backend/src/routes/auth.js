// Purpose: Implements registration, login, OTP verification, and password reset API routes.
const express = require("express");
const { body, validationResult } = require("express-validator");
const argon2 = require("argon2");
const rateLimit = require("express-rate-limit");
const prisma = require("../utils/prisma");
const { generateToken } = require("../utils/jwt");
const { createOtp, verifyOtp } = require("../utils/otp");
const { sendOtpEmail } = require("../utils/email");

const router = express.Router();

function sanitizeUser(user) {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    phone: user.phone,
    role: user.role,
    emailVerified: user.emailVerified,
  };
}

function authResponse(user) {
  return {
    token: generateToken(user.id, user.role),
    user: sanitizeUser(user),
  };
}

async function sendVerificationOtp(user) {
  const { code, throttled } = await createOtp({
    userId: user.id,
    email: user.email,
    purpose: "EMAIL_VERIFY",
  });
  if (throttled) {
    return { delivered: false, throttled: true };
  }
  return sendOtpEmail({ to: user.email, code, purpose: "EMAIL_VERIFY" });
}

// Protects login, registration, and OTP routes from repeated brute-force attempts.
const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 10,
  skip: () => process.env.NODE_ENV === "test",
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: "Too many auth requests, please try again in 15 minutes." },
});

router.use(authLimiter);

// These validators keep malformed auth requests out of the route handlers.
const registerValidation = [
  body("name").trim().notEmpty().withMessage("Name is required"),
  body("email")
    .trim()
    .isEmail()
    .withMessage("Valid email is required")
    .normalizeEmail(),
  body("phone").trim().notEmpty().withMessage("Phone number is required"),
  body("password")
    .isLength({ min: 8 })
    .withMessage("Password must be at least 8 characters"),
  body("role")
    .isIn(["PASSENGER", "BUS_OWNER"])
    .withMessage("Role must be PASSENGER or BUS_OWNER"),
];

const loginValidation = [
  body("email")
    .trim()
    .isEmail()
    .withMessage("Valid email is required")
    .normalizeEmail(),
  body("password").notEmpty().withMessage("Password is required"),
];

// Creates or refreshes an unverified passenger/owner account and sends an email OTP.
router.post("/register", registerValidation, async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return res.status(422).json({ errors: errors.array() });
  }

  const { name, email, phone, password, role } = req.body;

  try {
    // Check for existing user
    const existing = await prisma.user.findUnique({ where: { email } });
    if (existing) {
      if (existing.emailVerified) {
        return res.status(409).json({ error: "Email is already registered" });
      }

      const passwordHash = await argon2.hash(password);
      const user = await prisma.user.update({
        where: { id: existing.id },
        data: {
          name,
          phone,
          passwordHash,
          role,
          emailVerified: false,
        },
      });
      const emailResult = await sendVerificationOtp(user);

      return res.status(200).json({
        emailVerificationRequired: true,
        message: emailResult.throttled
          ? "A verification code was already sent. Please check your inbox."
          : "Verification code resent. Please verify your email using the OTP code sent to your inbox.",
        user: sanitizeUser(user),
        devOtp: emailResult.devCode,
      });
    }

    // Hash password with Argon2
    const passwordHash = await argon2.hash(password);

    const user = await prisma.user.create({
      data: {
        name,
        email,
        phone,
        passwordHash,
        role,
        emailVerified: false,
      },
    });

    const emailResult = await sendVerificationOtp(user);

    return res.status(201).json({
      emailVerificationRequired: true,
      message:
        "Account created. Please verify your email using the OTP code sent to your inbox.",
      user: sanitizeUser(user),
      devOtp: emailResult.devCode,
    });
  } catch (err) {
    console.error("[register] Error:", err.message);
    return res.status(500).json({ error: "Internal server error" });
  }
});

// Issues a JWT only after password and email-verification checks pass.
router.post("/login", loginValidation, async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return res.status(422).json({ errors: errors.array() });
  }

  const { email, password } = req.body;

  try {
    // Find user by email
    const user = await prisma.user.findUnique({ where: { email } });

    // Constant-time check: even if user not found, still call verify to avoid timing attacks
    if (!user) {
      console.warn(`[Auth Failure] User not found: "${email}"`);
      // Dummy hash to prevent timing oracle
      await argon2.hash("dummy_timing_guard");
      return res.status(401).json({ error: "User not found" });
    }

    // Verify password
    const valid = await argon2.verify(user.passwordHash, password);
    if (!valid) {
      console.warn(`[Auth Failure] Incorrect password for user: "${email}"`);
      return res.status(401).json({ error: "Incorrect password" });
    }

    if (
      (user.role === "PASSENGER" || user.role === "BUS_OWNER") &&
      !user.emailVerified
    ) {
      const emailResult = await sendVerificationOtp(user);
      return res.status(403).json({
        error: emailResult.throttled
          ? "Please verify your email using the OTP already sent to your inbox."
          : "Please verify your email before logging in.",
        emailVerificationRequired: true,
        email: user.email,
        devOtp: emailResult.devCode,
      });
    }

    // Generate JWT with 30-day expiry
    return res.status(200).json(authResponse(user));
  } catch (err) {
    console.error("[login] Error:", err.message);
    return res.status(500).json({ error: "Internal server error" });
  }
});

router.post(
  "/verify-email",
  [
    body("email")
      .trim()
      .isEmail()
      .withMessage("Valid email is required")
      .normalizeEmail(),
    body("otp")
      .trim()
      .isLength({ min: 6, max: 6 })
      .withMessage("A 6-digit OTP is required"),
  ],
  // Completes registration by matching the submitted OTP to the stored challenge.
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { email, otp } = req.body;

    try {
      const result = await verifyOtp({
        email,
        purpose: "EMAIL_VERIFY",
        code: otp,
      });
      if (result.error) return res.status(400).json({ error: result.error });

      const user = await prisma.user.update({
        where: { id: result.challenge.userId },
        data: { emailVerified: true },
      });

      return res.json(authResponse(user));
    } catch (err) {
      console.error("[verify-email] Error:", err.message);
      return res.status(500).json({ error: "Internal server error" });
    }
  },
);

router.post(
  "/resend-verification",
  [
    body("email")
      .trim()
      .isEmail()
      .withMessage("Valid email is required")
      .normalizeEmail(),
  ],
  // Sends a new verification code only if the account still needs verification.
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { email } = req.body;

    try {
      const user = await prisma.user.findUnique({ where: { email } });
      if (!user) return res.status(404).json({ error: "User not found" });
      if (user.emailVerified)
        return res.json({ message: "Email is already verified" });

      const emailResult = await sendVerificationOtp(user);
      return res.json({
        message: emailResult.throttled
          ? "A verification code was already sent. Please check your inbox."
          : "Verification code sent",
        devOtp: emailResult.devCode,
      });
    } catch (err) {
      console.error("[resend-verification] Error:", err.message);
      return res.status(500).json({ error: "Internal server error" });
    }
  },
);

router.post(
  "/forgot-password",
  [
    body("email")
      .trim()
      .isEmail()
      .withMessage("Valid email is required")
      .normalizeEmail(),
  ],
  // Starts password reset for an existing verified passenger or bus owner account.
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { email } = req.body;

    try {
      const user = await prisma.user.findUnique({ where: { email } });
      if (!user) {
        return res.json({
          message: "If this email exists, a reset code has been sent.",
        });
      }
      if (!["PASSENGER", "BUS_OWNER"].includes(user.role)) {
        return res.status(403).json({
          error:
            "Password reset is available for passengers and bus owners only.",
        });
      }
      if (!user.emailVerified) {
        return res.status(403).json({
          error: "Please verify your email before resetting your password.",
        });
      }
      const { code, throttled } = await createOtp({
        userId: user.id,
        email: user.email,
        purpose: "PASSWORD_RESET",
      });
      const emailResult = throttled
        ? { throttled: true }
        : await sendOtpEmail({
            to: user.email,
            code,
            purpose: "PASSWORD_RESET",
          });

      return res.json({
        message: emailResult.throttled
          ? "A reset code was already sent. Please check your inbox."
          : "If this email exists, a reset code has been sent.",
        devOtp: emailResult.devCode,
      });
    } catch (err) {
      console.error("[forgot-password] Error:", err.message);
      return res.status(500).json({ error: "Internal server error" });
    }
  },
);

router.post(
  "/reset-password",
  [
    body("email")
      .trim()
      .isEmail()
      .withMessage("Valid email is required")
      .normalizeEmail(),
    body("otp")
      .trim()
      .isLength({ min: 6, max: 6 })
      .withMessage("A 6-digit OTP is required"),
    body("password")
      .isLength({ min: 8 })
      .withMessage("Password must be at least 8 characters"),
  ],
  // Replaces the stored password hash after the reset OTP is verified.
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { email, otp, password } = req.body;

    try {
      const result = await verifyOtp({
        email,
        purpose: "PASSWORD_RESET",
        code: otp,
      });
      if (result.error) return res.status(400).json({ error: result.error });

      await prisma.user.update({
        where: { id: result.challenge.userId },
        data: {
          passwordHash: await argon2.hash(password),
          emailVerified: true,
        },
      });

      return res.json({
        message:
          "Password reset successful. Please log in with your new password.",
      });
    } catch (err) {
      console.error("[reset-password] Error:", err.message);
      return res.status(500).json({ error: "Internal server error" });
    }
  },
);

module.exports = router;
