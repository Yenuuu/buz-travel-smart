const express = require('express');
const argon2 = require('argon2');
const jwt = require('jsonwebtoken');
const { body, param, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const router = express.Router();

const JWT_SECRET = process.env.JWT_SECRET;

// POST /api/driver/bus-login
// No auth middleware — uses bus credentials
router.post('/bus-login', [
  body('busId').notEmpty().withMessage('busId is required'),
  body('password').notEmpty().withMessage('password is required')
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { busId, password } = req.body;

  try {
    let busDevice = null;
    
    // Check if busId is a valid UUID before querying BusDevice
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(busId);

    if (isUuid) {
      try {
        busDevice = await prisma.busDevice.findUnique({
          where: { busId },
          include: { bus: { include: { route: true } } }
        });
      } catch (e) {
        // Log query error but continue
        console.error('[bus-login] UUID lookup failed:', e.message);
      }
    }

    // Fallback: try finding by plateNumber if UUID lookup failed or input wasn't UUID
    if (!busDevice) {
      const bus = await prisma.bus.findUnique({ where: { plateNumber: busId } });
      if (bus) {
        busDevice = await prisma.busDevice.findUnique({
          where: { busId: bus.id },
          include: { bus: { include: { route: true } } }
        });
      }
    }

    if (!busDevice) {
      console.warn(`[Login Failure] Bus device not found for ID/Plate: "${busId}"`);
      await argon2.hash('dummy');
      return res.status(401).json({ error: 'Bus not found or invalid ID' });
    }

    const isValid = await argon2.verify(busDevice.passwordHash, password);
    if (!isValid) {
      console.warn(`[Login Failure] Incorrect password for Bus: "${busDevice.bus.plateNumber}"`);
      return res.status(401).json({ error: 'Incorrect bus password' });
    }

    const busSessionToken = jwt.sign({ busId: busDevice.busId, type: 'busSession' }, JWT_SECRET, { expiresIn: '8h' });

    res.json({
      busInfo: {
        id: busDevice.bus.id,
        plateNumber: busDevice.bus.plateNumber,
        routeId: busDevice.bus.routeId,
        routeName: busDevice.bus.route.name
      },
      busSessionToken
    });

  } catch (error) {
    console.error('[POST /api/driver/bus-login]', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/driver/assigned-drivers/:busId
router.get('/assigned-drivers/:busId', [
  param('busId').notEmpty().withMessage('busId is required')
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { busId } = req.params;

  try {
    const assignments = await prisma.busDriverAssignment.findMany({
      where: {
        busId,
        driver: {
          status: 'APPROVED'
        }
      },
      include: {
        driver: {
          select: {
            id: true,
            name: true
          }
        }
      }
    });

    const drivers = assignments.map(a => a.driver);
    res.json(drivers);

  } catch (error) {
    console.error('[GET /api/driver/assigned-drivers/:busId]', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/driver/verify-pin
router.post('/verify-pin', [
  body('driverId').notEmpty().withMessage('driverId is required'),
  body('pin').notEmpty().withMessage('pin is required')
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { driverId, pin } = req.body;

  try {
    const driver = await prisma.driver.findUnique({
      where: { id: driverId }
    });

    if (!driver || driver.status !== 'APPROVED') {
       await argon2.hash('dummy');
       return res.status(401).json({ error: 'Invalid driver or PIN' });
    }

    const isValid = await argon2.verify(driver.pinHash, pin);
    if (!isValid) {
      return res.status(401).json({ error: 'Invalid PIN' });
    }

    res.json({
      verified: true,
      driverName: driver.name
    });

  } catch (error) {
    console.error('[POST /api/driver/verify-pin]', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
