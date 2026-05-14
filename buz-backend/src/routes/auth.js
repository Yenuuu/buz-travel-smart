const express = require('express');
const { body, validationResult } = require('express-validator');
const argon2 = require('argon2');
const rateLimit = require('express-rate-limit');
// After running `npx prisma migrate dev`, the client is generated at:
//   buz-backend/generated/prisma  (path relative to src/routes/ = ../../generated/prisma)
const prisma = require('../utils/prisma');
const { generateToken } = require('../utils/jwt');

const router = express.Router();

// ─── Auth-specific rate limiter: 10 req / 15 min per IP ───────────────────────
const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 10,
  skip: () => process.env.NODE_ENV === 'test',
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many auth requests, please try again in 15 minutes.' },
});

router.use(authLimiter);

// ─── Validation rules ──────────────────────────────────────────────────────────
const registerValidation = [
  body('name')
    .trim()
    .notEmpty().withMessage('Name is required'),
  body('email')
    .trim()
    .isEmail().withMessage('Valid email is required')
    .normalizeEmail(),
  body('phone')
    .trim()
    .notEmpty().withMessage('Phone number is required'),
  body('password')
    .isLength({ min: 8 }).withMessage('Password must be at least 8 characters'),
  body('role')
    .isIn(['PASSENGER', 'BUS_OWNER']).withMessage('Role must be PASSENGER or BUS_OWNER'),
];

const loginValidation = [
  body('email')
    .trim()
    .isEmail().withMessage('Valid email is required')
    .normalizeEmail(),
  body('password')
    .notEmpty().withMessage('Password is required'),
];

// ─── POST /api/auth/register ───────────────────────────────────────────────────
router.post('/register', registerValidation, async (req, res) => {
  // Check validation errors
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return res.status(422).json({ errors: errors.array() });
  }

  const { name, email, phone, password, role } = req.body;

  try {
    // Check for existing user
    const existing = await prisma.user.findUnique({ where: { email } });
    if (existing) {
      return res.status(409).json({ error: 'Email is already registered' });
    }

    // Hash password with Argon2
    const passwordHash = await argon2.hash(password);

    // Create user in DB
    const user = await prisma.user.create({
      data: { name, email, phone, passwordHash, role },
    });

    // Generate JWT
    const token = generateToken(user.id, user.role);

    return res.status(201).json({
      token,
      user: {
        id: user.id,
        name: user.name,
        email: user.email,
        phone: user.phone,
        role: user.role,
      },
    });
  } catch (err) {
    console.error('[register] Error:', err.message);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// ─── POST /api/auth/login ──────────────────────────────────────────────────────
router.post('/login', loginValidation, async (req, res) => {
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
      await argon2.hash('dummy_timing_guard');
      return res.status(401).json({ error: 'User not found' });
    }

    // Verify password
    const valid = await argon2.verify(user.passwordHash, password);
    if (!valid) {
      console.warn(`[Auth Failure] Incorrect password for user: "${email}"`);
      return res.status(401).json({ error: 'Incorrect password' });
    }

    // Generate JWT with 30-day expiry
    const token = generateToken(user.id, user.role);

    return res.status(200).json({
      token,
      user: {
        id: user.id,
        name: user.name,
        email: user.email,
        role: user.role,
      },
    });
  } catch (err) {
    console.error('[login] Error:', err.message);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
