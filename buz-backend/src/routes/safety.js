const express = require('express');
const { body, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

// All safety routes require authentication
router.use(verifyToken);

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/safety/driver-info/:tripSessionId
// Returns safe, masked driver information for passengers
// ─────────────────────────────────────────────────────────────────────────────
router.get('/driver-info/:tripSessionId', async (req, res) => {
  const { tripSessionId } = req.params;

  try {
    const session = await prisma.tripSession.findUnique({
      where: { id: tripSessionId },
      include: {
        driver: true,
        bus: true,
      },
    });

    if (!session) {
      return res.status(404).json({ error: 'Trip session not found' });
    }

    const nic = session.driver.nicNumber;
    let maskedNic = '****';
    if (nic && nic.length > 4) {
      maskedNic = '****' + nic.slice(-4);
    }

    res.json({
      driverName: session.driver.name,
      maskedNic,
      busPlate: session.bus.plateNumber,
      driverPhoto: session.driver.nicImageUrl, // Ideally an actual photo, using what's available
    });
  } catch (err) {
    console.error('[GET /api/safety/driver-info]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/safety/sos
// Logs an emergency SOS event
// ─────────────────────────────────────────────────────────────────────────────
router.post('/sos', [
  body('boardingSessionId').notEmpty().withMessage('boardingSessionId is required'),
  body('latitude').isFloat().withMessage('latitude must be a float'),
  body('longitude').isFloat().withMessage('longitude must be a float'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { boardingSessionId, latitude, longitude } = req.body;
  const userId = req.user.userId;

  try {
    // Validate that the boarding session belongs to this user and is active
    const boardingSession = await prisma.boardingSession.findFirst({
      where: { id: boardingSessionId, userId, isActive: true },
      include: {
        user: { select: { id: true, name: true, phone: true } },
        fromStop: { select: { name: true } },
        toStop: { select: { name: true } },
        tripSession: {
          include: {
            bus: {
              include: { route: true },
            },
          },
        },
      },
    });

    if (!boardingSession) {
      return res.status(403).json({ error: 'Invalid or inactive boarding session' });
    }

    // Create SOS event
    const sosEvent = await prisma.sosEvent.create({
      data: {
        boardingSessionId,
        latitude,
        longitude,
      },
    });

    const alertPayload = {
      id: sosEvent.id,
      boardingSessionId,
      triggeredAt: sosEvent.triggeredAt,
      latitude,
      longitude,
      passenger: boardingSession.user,
      tripSessionId: boardingSession.tripSessionId,
      busPlate: boardingSession.tripSession.bus.plateNumber,
      routeName: boardingSession.tripSession.bus.route.name,
      routeNumber: boardingSession.tripSession.bus.route.routeNumber,
      fromStopName: boardingSession.fromStop.name,
      toStopName: boardingSession.toStop.name,
    };

    const io = req.app.get('io');
    if (io) {
      io.to('admin-alerts').emit('sos_alert', alertPayload);
    }

    // External integrations such as SMS or emergency services can hook in here.
    console.log(`🚨 SOS Triggered by user ${userId} at lat ${latitude}, lng ${longitude}`);

    res.status(201).json({
      logged: true,
      message: 'SOS received. Stay safe.',
      alert: alertPayload,
    });
  } catch (err) {
    console.error('[POST /api/safety/sos]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/safety/complaint
// Submits a text complaint about the journey
// ─────────────────────────────────────────────────────────────────────────────
router.post('/complaint', [
  body('boardingSessionId').notEmpty().withMessage('boardingSessionId is required'),
  body('description').trim().notEmpty().withMessage('description is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { boardingSessionId, description } = req.body;
  const userId = req.user.userId;

  try {
    // Validate session
    const boardingSession = await prisma.boardingSession.findFirst({
      where: { id: boardingSessionId, userId },
    });

    if (!boardingSession) {
      return res.status(403).json({ error: 'Invalid boarding session' });
    }

    // Create complaint
    await prisma.complaint.create({
      data: {
        boardingSessionId,
        description,
      },
    });

    res.status(201).json({ submitted: true });
  } catch (err) {
    console.error('[POST /api/safety/complaint]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/safety/complaints-all
// Returns all complaints for admin viewing (Requires ADMIN role)
// ─────────────────────────────────────────────────────────────────────────────
router.get('/complaints-all', async (req, res) => {
  if (req.user.role !== 'ADMIN') {
    return res.status(403).json({ error: 'Access denied. Admin only.' });
  }

  try {
    const complaints = await prisma.complaint.findMany({
      orderBy: { createdAt: 'desc' },
      include: {
        boardingSession: {
          include: {
            tripSession: {
              include: {
                bus: {
                  include: { route: true }
                }
              }
            }
          }
        }
      }
    });

    res.json(complaints);
  } catch (err) {
    console.error('[GET /api/safety/complaints-all]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
