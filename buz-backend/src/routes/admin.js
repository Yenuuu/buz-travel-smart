const express = require('express');
const argon2 = require('argon2');
const { body, param, validationResult } = require('express-validator');
// Generated after `npx prisma migrate dev`; path is relative to src/routes/
const prisma = require('../utils/prisma');
const { verifyToken, requireRole } = require('../middleware/auth');

const router = express.Router();

// All admin routes require authentication + ADMIN role
router.use(verifyToken);
router.use(requireRole('ADMIN'));

// ─── Helper ───────────────────────────────────────────────────────────────────
function handleValidation(req, res) {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    res.status(422).json({ errors: errors.array() });
    return true;
  }
  return false;
}

const busUpdateValidators = [
  param('id').trim().notEmpty(),
  body('plateNumber').optional().trim().notEmpty(),
  body('type').optional().isIn(['AC', 'NON_AC']),
  body('routeId').optional().trim().notEmpty(),
  body('status').optional().isIn(['PENDING', 'APPROVED', 'REJECTED']),
  body('seatBookingEnabled').optional().isBoolean(),
  body('seatPlanJson').optional({ nullable: true }).custom((value) => {
    if (value === null || value === '') return true;
    if (typeof value !== 'string') throw new Error('seatPlanJson must be a JSON string');
    JSON.parse(value);
    return true;
  }),
  body('timeSlots').optional({ nullable: true }).custom((value) => {
    if (value === null || value === '') return true;
    if (typeof value !== 'string') throw new Error('timeSlots must be a JSON string');
    const parsed = JSON.parse(value);
    if (!Array.isArray(parsed)) throw new Error('timeSlots must be a JSON array');
    return true;
  }),
];

const driverUpdateValidators = [
  param('id').trim().notEmpty(),
  body('name').optional().trim().notEmpty(),
  body('nicNumber').optional().trim().notEmpty(),
  body('nicImageUrl').optional().trim(),
  body('nicBackImageUrl').optional().trim(),
  body('licenseImageUrl').optional().trim(),
  body('licenseBackImageUrl').optional().trim(),
  body('status').optional().isIn(['PENDING', 'APPROVED', 'REJECTED']),
];

async function assignApprovedDriversToBus(busId) {
  const bus = await prisma.bus.findUnique({ where: { id: busId } });
  if (!bus) return [];

  const approvedDrivers = await prisma.driver.findMany({
    where: {
      busOwnerId: bus.busOwnerId,
      status: 'APPROVED',
    },
    select: { id: true },
  });

  const existingAssignments = await prisma.busDriverAssignment.findMany({
    where: { busId },
    select: { driverId: true },
  });
  const assignedDriverIds = new Set(
    existingAssignments.map((assignment) => assignment.driverId)
  );

  const missingAssignments = approvedDrivers
    .filter((driver) => !assignedDriverIds.has(driver.id))
    .map((driver) => ({ busId, driverId: driver.id }));

  if (missingAssignments.length > 0) {
    await prisma.busDriverAssignment.createMany({ data: missingAssignments });
  }

  return missingAssignments;
}

async function assignDriverToApprovedBuses(driverId) {
  const driver = await prisma.driver.findUnique({ where: { id: driverId } });
  if (!driver) return [];

  const approvedBuses = await prisma.bus.findMany({
    where: {
      busOwnerId: driver.busOwnerId,
      status: 'APPROVED',
    },
    select: { id: true },
  });

  const existingAssignments = await prisma.busDriverAssignment.findMany({
    where: { driverId },
    select: { busId: true },
  });
  const assignedBusIds = new Set(
    existingAssignments.map((assignment) => assignment.busId)
  );

  const missingAssignments = approvedBuses
    .filter((bus) => !assignedBusIds.has(bus.id))
    .map((bus) => ({ busId: bus.id, driverId }));

  if (missingAssignments.length > 0) {
    await prisma.busDriverAssignment.createMany({ data: missingAssignments });
  }

  return missingAssignments;
}

// ══════════════════════════════════════════════════════════════════════════════
// ROUTE MANAGEMENT
// ══════════════════════════════════════════════════════════════════════════════

// POST /api/admin/routes — create a new route
router.post(
  '/routes',
  [
    body('routeNumber').trim().notEmpty().withMessage('routeNumber is required'),
    body('name').trim().notEmpty().withMessage('name is required'),
    body('description').optional().trim(),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { routeNumber, name, description } = req.body;
    try {
      const existing = await prisma.route.findUnique({ where: { routeNumber } });
      if (existing) return res.status(409).json({ error: 'Route number already exists' });

      const route = await prisma.route.create({ data: { routeNumber, name, description } });
      res.status(201).json(route);
    } catch (err) {
      console.error('[POST /routes]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// GET /api/admin/routes — list all routes
router.get('/routes', async (req, res) => {
  try {
    const routes = await prisma.route.findMany({
      orderBy: { routeNumber: 'asc' },
      include: { _count: { select: { stops: true, buses: true } } },
    });
    res.json(routes);
  } catch (err) {
    console.error('[GET /routes]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ══════════════════════════════════════════════════════════════════════════════
// STOP MANAGEMENT
// ══════════════════════════════════════════════════════════════════════════════

// POST /api/admin/stops — create a stop
router.post(
  '/stops',
  [
    body('routeId').trim().notEmpty().withMessage('routeId is required'),
    body('name').trim().notEmpty().withMessage('name is required'),
    body('sequence').isInt({ min: 1 }).withMessage('sequence must be a positive integer'),
    body('latitude').isFloat().withMessage('latitude must be a float'),
    body('longitude').isFloat().withMessage('longitude must be a float'),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { routeId, name, sequence, latitude, longitude } = req.body;
    try {
      const route = await prisma.route.findUnique({ where: { id: routeId } });
      if (!route) return res.status(404).json({ error: 'Route not found' });

      const stop = await prisma.stop.create({
        data: { routeId, name, sequence, latitude, longitude },
      });
      res.status(201).json(stop);
    } catch (err) {
      console.error('[POST /stops]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// GET /api/admin/routes/:routeId/stops — stops ordered by sequence ASC
router.get('/routes/:routeId/stops', async (req, res) => {
  const { routeId } = req.params;
  try {
    const route = await prisma.route.findUnique({ where: { id: routeId } });
    if (!route) return res.status(404).json({ error: 'Route not found' });

    const stops = await prisma.stop.findMany({
      where: { routeId },
      orderBy: { sequence: 'asc' },
    });
    res.json(stops);
  } catch (err) {
    console.error('[GET /routes/:routeId/stops]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ══════════════════════════════════════════════════════════════════════════════
// FARE MANAGEMENT (Sri Lankan Fare Stage/Section System)
// ══════════════════════════════════════════════════════════════════════════════

// POST /api/admin/fares — create a fare
router.post(
  '/fares',
  [
    body('routeId').trim().notEmpty().withMessage('routeId is required'),
    body('fromStopId').trim().notEmpty().withMessage('fromStopId is required'),
    body('toStopId').trim().notEmpty().withMessage('toStopId is required'),
    body('basePrice').isFloat({ min: 0 }).withMessage('basePrice must be a non-negative number'),
    body('acSurcharge').isFloat({ min: 0 }).withMessage('acSurcharge must be a non-negative number'),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { routeId, fromStopId, toStopId, basePrice, acSurcharge } = req.body;
    try {
      // Validate existence
      const [route, fromStop, toStop] = await Promise.all([
        prisma.route.findUnique({ where: { id: routeId } }),
        prisma.stop.findUnique({ where: { id: fromStopId } }),
        prisma.stop.findUnique({ where: { id: toStopId } }),
      ]);
      if (!route) return res.status(404).json({ error: 'Route not found' });
      if (!fromStop) return res.status(404).json({ error: 'fromStop not found' });
      if (!toStop) return res.status(404).json({ error: 'toStop not found' });
      if (fromStop.sequence >= toStop.sequence) {
        return res.status(400).json({ error: 'fromStop sequence must be less than toStop sequence' });
      }

      const fare = await prisma.fare.create({
        data: { routeId, fromStopId, toStopId, basePrice, acSurcharge },
        include: { fromStop: true, toStop: true },
      });
      res.status(201).json(fare);
    } catch (err) {
      console.error('[POST /fares]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// PATCH /api/admin/fares/:fareId — update fare prices
router.patch(
  '/fares/:fareId',
  [
    param('fareId').trim().notEmpty(),
    body('basePrice').optional().isFloat({ min: 0 }),
    body('acSurcharge').optional().isFloat({ min: 0 }),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { fareId } = req.params;
    const { basePrice, acSurcharge } = req.body;
    try {
      const fare = await prisma.fare.findUnique({ where: { id: fareId } });
      if (!fare) return res.status(404).json({ error: 'Fare not found' });

      const updated = await prisma.fare.update({
        where: { id: fareId },
        data: {
          ...(basePrice !== undefined && { basePrice: Number(basePrice) }),
          ...(acSurcharge !== undefined && { acSurcharge: Number(acSurcharge) }),
        },
        include: { fromStop: true, toStop: true },
      });
      res.json(updated);
    } catch (err) {
      console.error('[PATCH /fares/:fareId]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// GET /api/admin/routes/:routeId/fares — all fares for a route
router.get('/routes/:routeId/fares', async (req, res) => {
  const { routeId } = req.params;
  try {
    const fares = await prisma.fare.findMany({
      where: { routeId },
      include: { fromStop: true, toStop: true },
      orderBy: [{ fromStop: { sequence: 'asc' } }, { toStop: { sequence: 'asc' } }],
    });
    res.json(fares);
  } catch (err) {
    console.error('[GET /routes/:routeId/fares]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ══════════════════════════════════════════════════════════════════════════════
// BUS APPROVAL MANAGEMENT
// ══════════════════════════════════════════════════════════════════════════════

// GET /api/admin/pending-buses
router.get('/pending-buses', async (req, res) => {
  try {
    const buses = await prisma.bus.findMany({
      where: { status: 'PENDING' },
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
        route: { select: { routeNumber: true, name: true } },
      },
      orderBy: { createdAt: 'asc' },
    });
    res.json(buses);
  } catch (err) {
    console.error('[GET /pending-buses]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/admin/buses
router.get('/buses', async (req, res) => {
  try {
    const buses = await prisma.bus.findMany({
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
        route: { select: { id: true, routeNumber: true, name: true } },
        device: { select: { id: true } },
        _count: {
          select: {
            assignments: true,
            tripSessions: true,
            seatBookings: true,
          },
        },
      },
      orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
    });
    res.json(buses);
  } catch (err) {
    console.error('[GET /buses]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/buses/:id
router.patch('/buses/:id', busUpdateValidators, async (req, res) => {
  if (handleValidation(req, res)) return;
  const { id } = req.params;
  const {
    plateNumber,
    type,
    routeId,
    status,
    seatBookingEnabled,
    seatPlanJson,
    timeSlots,
  } = req.body;

  try {
    const bus = await prisma.bus.findUnique({ where: { id } });
    if (!bus) return res.status(404).json({ error: 'Bus not found' });

    if (plateNumber && plateNumber !== bus.plateNumber) {
      const existing = await prisma.bus.findUnique({ where: { plateNumber } });
      if (existing) return res.status(409).json({ error: 'Plate number already exists' });
    }

    if (routeId) {
      const route = await prisma.route.findUnique({ where: { id: routeId } });
      if (!route) return res.status(404).json({ error: 'Route not found' });
    }

    const updated = await prisma.bus.update({
      where: { id },
      data: {
        ...(plateNumber !== undefined && { plateNumber }),
        ...(type !== undefined && { type }),
        ...(routeId !== undefined && { routeId }),
        ...(status !== undefined && { status }),
        ...(seatBookingEnabled !== undefined && { seatBookingEnabled }),
        ...(seatPlanJson !== undefined && { seatPlanJson: seatPlanJson || null }),
        ...(timeSlots !== undefined && { timeSlots: timeSlots || null }),
      },
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
        route: { select: { id: true, routeNumber: true, name: true } },
        device: { select: { id: true } },
        _count: {
          select: { assignments: true, tripSessions: true, seatBookings: true },
        },
      },
    });

    if (updated.status === 'APPROVED') {
      await prisma.busDevice.upsert({
        where: { busId: id },
        update: {},
        create: {
          busId: id,
          passwordHash: await argon2.hash('bus123'),
        },
      });
      await assignApprovedDriversToBus(id);
    } else {
      await prisma.$transaction([
        prisma.tripSession.updateMany({
          where: { busId: id, isActive: true },
          data: { isActive: false, endedAt: new Date() },
        }),
        prisma.busDriverAssignment.deleteMany({ where: { busId: id } }),
        prisma.busDevice.deleteMany({ where: { busId: id } }),
      ]);
    }

    res.json(updated);
  } catch (err) {
    console.error('[PATCH /buses/:id]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/buses/:id/password
router.patch(
  '/buses/:id/password',
  [
    param('id').trim().notEmpty(),
    body('password').isLength({ min: 4 }).withMessage('password must be at least 4 characters'),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { id } = req.params;
    const { password } = req.body;

    try {
      const bus = await prisma.bus.findUnique({ where: { id } });
      if (!bus) return res.status(404).json({ error: 'Bus not found' });

      const passwordHash = await argon2.hash(password);
      await prisma.busDevice.upsert({
        where: { busId: id },
        update: { passwordHash },
        create: { busId: id, passwordHash },
      });

      res.json({ message: 'Bus password updated' });
    } catch (err) {
      console.error('[PATCH /buses/:id/password]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// DELETE /api/admin/buses/:id
router.delete('/buses/:id', [param('id').trim().notEmpty()], async (req, res) => {
  if (handleValidation(req, res)) return;
  const { id } = req.params;

  try {
    const bus = await prisma.bus.findUnique({
      where: { id },
      include: {
        _count: {
          select: {
            tripSessions: true,
            seatBookings: true,
          },
        },
      },
    });
    if (!bus) return res.status(404).json({ error: 'Bus not found' });

    const hasHistory = bus._count.tripSessions > 0 || bus._count.seatBookings > 0;
    if (hasHistory) {
      await prisma.$transaction([
        prisma.tripSession.updateMany({
          where: { busId: id, isActive: true },
          data: { isActive: false, endedAt: new Date() },
        }),
        prisma.busDriverAssignment.deleteMany({ where: { busId: id } }),
        prisma.busDevice.deleteMany({ where: { busId: id } }),
        prisma.bus.update({ where: { id }, data: { status: 'REJECTED' } }),
      ]);
      return res.json({
        message: 'Bus removed from active system and retained for history',
        mode: 'deactivated',
      });
    }

    await prisma.$transaction([
      prisma.busDriverAssignment.deleteMany({ where: { busId: id } }),
      prisma.busDevice.deleteMany({ where: { busId: id } }),
      prisma.bus.delete({ where: { id } }),
    ]);
    res.json({ message: 'Bus deleted', mode: 'deleted' });
  } catch (err) {
    console.error('[DELETE /buses/:id]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/buses/:id/approve
router.patch('/buses/:id/approve', async (req, res) => {
  const { id } = req.params;
  try {
    const bus = await prisma.bus.findUnique({ where: { id } });
    if (!bus) return res.status(404).json({ error: 'Bus not found' });

    const devicePassword = 'bus123';
    const passwordHash = await argon2.hash(devicePassword);
    const updated = await prisma.bus.update({
      where: { id },
      data: { status: 'APPROVED' },
    });
    await prisma.busDevice.upsert({
      where: { busId: id },
      update: {},
      create: {
        busId: id,
        passwordHash,
      },
    });
    const assignments = await assignApprovedDriversToBus(id);
    res.json({
      message: 'Bus approved',
      bus: updated,
      devicePassword,
      assignedDrivers: assignments.length,
    });
  } catch (err) {
    console.error('[PATCH /buses/:id/approve]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/buses/:id/reject
router.patch('/buses/:id/reject', async (req, res) => {
  const { id } = req.params;
  try {
    const bus = await prisma.bus.findUnique({ where: { id } });
    if (!bus) return res.status(404).json({ error: 'Bus not found' });

    const updated = await prisma.bus.update({
      where: { id },
      data: { status: 'REJECTED' },
    });
    res.json({ message: 'Bus rejected', bus: updated });
  } catch (err) {
    console.error('[PATCH /buses/:id/reject]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ══════════════════════════════════════════════════════════════════════════════
// DRIVER APPROVAL MANAGEMENT
// ══════════════════════════════════════════════════════════════════════════════

// GET /api/admin/pending-drivers
router.get('/pending-drivers', async (req, res) => {
  try {
    const drivers = await prisma.driver.findMany({
      where: { status: 'PENDING' },
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
      },
      orderBy: { createdAt: 'asc' },
    });
    res.json(drivers);
  } catch (err) {
    console.error('[GET /pending-drivers]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/admin/drivers
router.get('/drivers', async (req, res) => {
  try {
    const drivers = await prisma.driver.findMany({
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
        _count: {
          select: {
            assignments: true,
            tripSessions: true,
          },
        },
      },
      orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
    });
    res.json(drivers);
  } catch (err) {
    console.error('[GET /drivers]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/drivers/:id
router.patch('/drivers/:id', driverUpdateValidators, async (req, res) => {
  if (handleValidation(req, res)) return;
  const { id } = req.params;
  const {
    name,
    nicNumber,
    nicImageUrl,
    nicBackImageUrl,
    licenseImageUrl,
    licenseBackImageUrl,
    status,
  } = req.body;

  try {
    const driver = await prisma.driver.findUnique({ where: { id } });
    if (!driver) return res.status(404).json({ error: 'Driver not found' });

    const updated = await prisma.driver.update({
      where: { id },
      data: {
        ...(name !== undefined && { name }),
        ...(nicNumber !== undefined && { nicNumber }),
        ...(nicImageUrl !== undefined && { nicImageUrl }),
        ...(nicBackImageUrl !== undefined && { nicBackImageUrl }),
        ...(licenseImageUrl !== undefined && { licenseImageUrl }),
        ...(licenseBackImageUrl !== undefined && { licenseBackImageUrl }),
        ...(status !== undefined && { status }),
      },
      include: {
        busOwner: { select: { id: true, name: true, email: true, phone: true } },
        _count: { select: { assignments: true, tripSessions: true } },
      },
    });

    if (updated.status === 'APPROVED') {
      await assignDriverToApprovedBuses(id);
    } else {
      await prisma.$transaction([
        prisma.tripSession.updateMany({
          where: { driverId: id, isActive: true },
          data: { isActive: false, endedAt: new Date() },
        }),
        prisma.busDriverAssignment.deleteMany({ where: { driverId: id } }),
      ]);
    }

    res.json(updated);
  } catch (err) {
    console.error('[PATCH /drivers/:id]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/drivers/:id/pin
router.patch(
  '/drivers/:id/pin',
  [
    param('id').trim().notEmpty(),
    body('pin').isLength({ min: 4, max: 4 }).isNumeric().withMessage('PIN must be exactly 4 digits'),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;
    const { id } = req.params;
    const { pin } = req.body;

    try {
      const driver = await prisma.driver.findUnique({ where: { id } });
      if (!driver) return res.status(404).json({ error: 'Driver not found' });

      await prisma.driver.update({
        where: { id },
        data: { pinHash: await argon2.hash(pin) },
      });

      res.json({ message: 'Driver PIN updated' });
    } catch (err) {
      console.error('[PATCH /drivers/:id/pin]', err.message);
      res.status(500).json({ error: 'Internal server error' });
    }
  }
);

// DELETE /api/admin/drivers/:id
router.delete('/drivers/:id', [param('id').trim().notEmpty()], async (req, res) => {
  if (handleValidation(req, res)) return;
  const { id } = req.params;

  try {
    const driver = await prisma.driver.findUnique({
      where: { id },
      include: { _count: { select: { tripSessions: true } } },
    });
    if (!driver) return res.status(404).json({ error: 'Driver not found' });

    if (driver._count.tripSessions > 0) {
      await prisma.$transaction([
        prisma.tripSession.updateMany({
          where: { driverId: id, isActive: true },
          data: { isActive: false, endedAt: new Date() },
        }),
        prisma.busDriverAssignment.deleteMany({ where: { driverId: id } }),
        prisma.driver.update({ where: { id }, data: { status: 'REJECTED' } }),
      ]);
      return res.json({
        message: 'Driver removed from active system and retained for history',
        mode: 'deactivated',
      });
    }

    await prisma.$transaction([
      prisma.busDriverAssignment.deleteMany({ where: { driverId: id } }),
      prisma.driver.delete({ where: { id } }),
    ]);
    res.json({ message: 'Driver deleted', mode: 'deleted' });
  } catch (err) {
    console.error('[DELETE /drivers/:id]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/drivers/:id/approve
router.patch('/drivers/:id/approve', async (req, res) => {
  const { id } = req.params;
  try {
    const driver = await prisma.driver.findUnique({ where: { id } });
    if (!driver) return res.status(404).json({ error: 'Driver not found' });

    const updated = await prisma.driver.update({
      where: { id },
      data: { status: 'APPROVED' },
    });
    const assignments = await assignDriverToApprovedBuses(id);
    res.json({
      message: 'Driver approved',
      driver: updated,
      assignedBuses: assignments.length,
    });
  } catch (err) {
    console.error('[PATCH /drivers/:id/approve]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// PATCH /api/admin/drivers/:id/reject
router.patch('/drivers/:id/reject', async (req, res) => {
  const { id } = req.params;
  try {
    const driver = await prisma.driver.findUnique({ where: { id } });
    if (!driver) return res.status(404).json({ error: 'Driver not found' });

    const updated = await prisma.driver.update({
      where: { id },
      data: { status: 'REJECTED' },
    });
    res.json({ message: 'Driver rejected', driver: updated });
  } catch (err) {
    console.error('[PATCH /drivers/:id/reject]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
