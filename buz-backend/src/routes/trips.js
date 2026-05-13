const express = require('express');
const { body, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const { haversine } = require('../socket/tracking');
const { deactivateStaleTrips, freshActiveTripWhere } = require('../utils/tripFreshness');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();
// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/start
// Accepts: { busId, driverId }
// Creates a new active TripSession
// ─────────────────────────────────────────────────────────────────────────────
router.post('/start', [
  body('busId').notEmpty().withMessage('busId is required'),
  body('driverId').notEmpty().withMessage('driverId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { busId, driverId } = req.body;

  try {
    await deactivateStaleTrips();

    const assignment = await prisma.busDriverAssignment.findFirst({
      where: { busId, driverId },
    });

    if (!assignment) {
      return res.status(400).json({ error: 'Driver is not assigned to this bus' });
    }

    const existingTrip = await prisma.tripSession.findFirst({
      where: freshActiveTripWhere({ busId }),
      orderBy: { startedAt: 'desc' },
    });

    if (existingTrip) {
      await prisma.tripSession.updateMany({
        where: {
          busId,
          isActive: true,
          id: { not: existingTrip.id },
        },
        data: { isActive: false, endedAt: new Date() },
      });

      const activeTrip = await prisma.tripSession.update({
        where: { id: existingTrip.id },
        data: { driverId, lastLocationAt: new Date() },
      });

      return res.json({
        tripSessionId: activeTrip.id,
        alreadyActive: true,
      });
    }

    const tripSession = await prisma.tripSession.create({
      data: {
        busId,
        driverId,
        isActive: true,
        startedAt: new Date(),
        lastLocationAt: new Date(),
      },
    });
    res.json({ tripSessionId: tripSession.id });
  } catch (err) {
    console.error('[POST /api/trips/start]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/end
// Accepts: { tripSessionId }
// Marks session inactive, broadcasts journey_ended via socket
// ─────────────────────────────────────────────────────────────────────────────
router.post('/end', [
  body('tripSessionId').notEmpty().withMessage('tripSessionId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { tripSessionId } = req.body;

  try {
    await prisma.tripSession.update({
      where: { id: tripSessionId },
      data: { isActive: false, endedAt: new Date() },
    });

    const io = req.app.get('io');
    if (io) {
      io.to(`trip-${tripSessionId}`).emit('journey_ended', {
        type: 'journey_ended',
        tripSessionId,
      });
    }

    res.json({ ended: true });
  } catch (err) {
    console.error('[POST /api/trips/end]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/trips/active
// Returns all currently active trip sessions with full bus/driver/route info
// ─────────────────────────────────────────────────────────────────────────────
router.get('/active', async (req, res) => {
  try {
    await deactivateStaleTrips();

    const sessions = await prisma.tripSession.findMany({
      where: freshActiveTripWhere(),
      include: {
        bus: {
          include: {
            route: { select: { id: true, routeNumber: true, name: true } },
          },
        },
        driver: { select: { id: true, name: true } },
      },
    });

    const result = sessions.map((s) => ({
      id: s.id,
      tripSessionId: s.id,
      busId: s.busId,
      plateNumber: s.bus.plateNumber,
      routeId: s.bus.routeId,
      routeNumber: s.bus.route.routeNumber,
      routeName: s.bus.route.name,
      currentLatitude: s.currentLatitude,
      currentLongitude: s.currentLongitude,
      currentLat: s.currentLatitude,
      currentLng: s.currentLongitude,
      lastLat: s.currentLatitude,
      lastLng: s.currentLongitude,
      currentSpeedKmh: s.currentSpeedKmh,
      driverId: s.driverId,
      driverName: s.driver.name,
      bus: {
        id: s.busId,
        plateNumber: s.bus.plateNumber,
        routeId: s.bus.routeId,
        route: {
          id: s.bus.route.id,
          routeNumber: s.bus.route.routeNumber,
          name: s.bus.route.name,
        },
      },
      driver: {
        id: s.driverId,
        name: s.driver.name,
      },
      startedAt: s.startedAt,
    }));

    res.json(result);
  } catch (err) {
    console.error('[GET /api/trips/active]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/geofence-check
// Accepts: { userId, userLatitude, userLongitude }
// Finds all active buses within 150m of the user
// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/location
// Accepts: { tripSessionId, latitude, longitude, speed, timestamp }
// Updates the latest bus location and broadcasts it to subscribed clients.
router.post('/location', [
  body('tripSessionId').notEmpty().withMessage('tripSessionId is required'),
  body('latitude').isFloat().withMessage('latitude must be a float'),
  body('longitude').isFloat().withMessage('longitude must be a float'),
  body('speed').optional().isFloat().withMessage('speed must be a float'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { tripSessionId, timestamp } = req.body;
  const latitude = Number(req.body.latitude);
  const longitude = Number(req.body.longitude);
  const speedKmh = req.body.speed == null ? 0 : Number(req.body.speed);
  const normalizedSpeed = Number.isFinite(speedKmh) ? speedKmh : 0;

  try {
    const session = await prisma.tripSession.findFirst({
      where: { id: tripSessionId, isActive: true },
    });

    if (!session) {
      return res.status(404).json({ error: 'Trip session not found or not active' });
    }

    await prisma.tripSession.update({
      where: { id: tripSessionId },
      data: {
        currentLatitude: latitude,
        currentLongitude: longitude,
        currentSpeedKmh: normalizedSpeed,
        lastLocationAt: new Date(),
      },
    });

    const payload = {
      type: 'location',
      tripSessionId,
      latitude,
      longitude,
      lat: latitude,
      lng: longitude,
      currentLatitude: latitude,
      currentLongitude: longitude,
      speed: normalizedSpeed,
      speedKmh: normalizedSpeed,
      timestamp: timestamp ?? new Date().toISOString(),
    };

    const io = req.app.get('io');
    if (io) {
      io.to(`trip-${tripSessionId}`).emit('location_update', payload);
      io.to(`trip-${tripSessionId}`).emit('location', payload);
    }

    res.json({ updated: true, ...payload });
  } catch (err) {
    console.error('[POST /api/trips/location]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

router.post('/geofence-check', [
  body('userId').notEmpty().withMessage('userId is required'),
  body('userLatitude').isFloat().withMessage('userLatitude must be a float'),
  body('userLongitude').isFloat().withMessage('userLongitude must be a float'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { userLatitude, userLongitude } = req.body;
  const GEOFENCE_RADIUS_M = 75;

  try {
    await deactivateStaleTrips();

    const activeSessions = await prisma.tripSession.findMany({
      where: freshActiveTripWhere(),
      include: {
        bus: {
          include: {
            route: { select: { routeNumber: true, name: true } },
          },
        },
      },
    });

    const nearbyBuses = [];

    for (const session of activeSessions) {
      if (session.currentLatitude == null || session.currentLongitude == null) continue;

      const distanceMetres = haversine(
        userLatitude,
        userLongitude,
        session.currentLatitude,
        session.currentLongitude
      );

      if (distanceMetres < GEOFENCE_RADIUS_M) {
        nearbyBuses.push({
          tripSessionId: session.id,
          busId: session.busId,
          routeId: session.bus.routeId,
          plateNumber: session.bus.plateNumber,
          busPlate: session.bus.plateNumber,
          routeNumber: session.bus.route.routeNumber,
          routeName: session.bus.route.name,
          currentLatitude: session.currentLatitude,
          currentLongitude: session.currentLongitude,
          currentSpeedKmh: session.currentSpeedKmh,
          distanceMetres: Math.round(distanceMetres),
          boardingRadiusMetres: GEOFENCE_RADIUS_M,
        });
      }
    }

    // Sort by proximity (closest first)
    nearbyBuses.sort((a, b) => a.distanceMetres - b.distanceMetres);

    res.json(nearbyBuses);
  } catch (err) {
    console.error('[POST /api/trips/geofence-check]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/confirm-boarding
// Accepts: { userId, tripSessionId, fromStopId, toStopId }
// Creates a BoardingSession confirming the passenger is on the bus
// ─────────────────────────────────────────────────────────────────────────────
router.post('/confirm-boarding', [
  body('userId').notEmpty().withMessage('userId is required'),
  body('tripSessionId').notEmpty().withMessage('tripSessionId is required'),
  body('fromStopId').notEmpty().withMessage('fromStopId is required'),
  body('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { userId, tripSessionId, fromStopId, toStopId } = req.body;

  try {
    // Confirm the trip is still active before creating session
    const tripSession = await prisma.tripSession.findFirst({
      where: { id: tripSessionId, isActive: true },
    });

    if (!tripSession) {
      return res.status(400).json({ error: 'Trip session is not active or does not exist' });
    }

    const now = new Date();
    await prisma.boardingSession.updateMany({
      where: { userId, isActive: true },
      data: { isActive: false, lastVerifiedAt: now },
    });

    const boardingSession = await prisma.boardingSession.create({
      data: {
        userId,
        tripSessionId,
        fromStopId,
        toStopId,
        geofenceTriggeredAt: now,
        boardingConfirmedAt: now,
        isActive: true,
      },
    });

    res.status(201).json({ boardingSessionId: boardingSession.id });
  } catch (err) {
    console.error('[POST /api/trips/confirm-boarding]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/trips/verify-still-onboard
// Accepts: { boardingSessionId, userLatitude, userLongitude }
// Haversine check: if user > 500m from bus current location → off board
// ─────────────────────────────────────────────────────────────────────────────
router.post('/verify-still-onboard', [
  body('boardingSessionId').notEmpty().withMessage('boardingSessionId is required'),
  body('userLatitude').isFloat().withMessage('userLatitude must be a float'),
  body('userLongitude').isFloat().withMessage('userLongitude must be a float'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { boardingSessionId, userLatitude, userLongitude } = req.body;
  const OFF_BOARD_THRESHOLD_M = 120;
  const DESTINATION_RADIUS_M = 100;

  try {
    const boarding = await prisma.boardingSession.findUnique({
      where: { id: boardingSessionId },
      include: {
        tripSession: true,
        toStop: true,
      },
    });

    if (!boarding) {
      return res.status(404).json({ error: 'Boarding session not found' });
    }

    const trip = boarding.tripSession;

    if (trip.currentLatitude == null || trip.currentLongitude == null) {
      // Bus has no location data yet — assume still on board
      return res.json({
        onBoard: true,
        offBoardThresholdMetres: OFF_BOARD_THRESHOLD_M,
        destinationRadiusMetres: DESTINATION_RADIUS_M,
      });
    }

    const distanceMetres = haversine(
      userLatitude,
      userLongitude,
      trip.currentLatitude,
      trip.currentLongitude
    );

    if (distanceMetres > OFF_BOARD_THRESHOLD_M) {
      return res.json({
        onBoard: false,
        distanceMetres: Math.round(distanceMetres),
        offBoardThresholdMetres: OFF_BOARD_THRESHOLD_M,
        destinationRadiusMetres: DESTINATION_RADIUS_M,
      });
    }

    const destinationDistanceMetres = haversine(
      userLatitude,
      userLongitude,
      boarding.toStop.latitude,
      boarding.toStop.longitude
    );
    const nearDestination = destinationDistanceMetres <= DESTINATION_RADIUS_M;

    // Still on board — update lastVerifiedAt
    await prisma.boardingSession.update({
      where: { id: boardingSessionId },
      data: { lastVerifiedAt: new Date() },
    });

    return res.json({
      onBoard: true,
      distanceMetres: Math.round(distanceMetres),
      destinationDistanceMetres: Math.round(destinationDistanceMetres),
      nearDestination,
      offBoardThresholdMetres: OFF_BOARD_THRESHOLD_M,
      destinationRadiusMetres: DESTINATION_RADIUS_M,
    });
  } catch (err) {
    console.error('[POST /api/trips/verify-still-onboard]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

router.post('/end-boarding', verifyToken, [
  body('boardingSessionId').notEmpty().withMessage('boardingSessionId is required'),
  body('fareCharged').optional().isFloat({ min: 0 }).withMessage('fareCharged must be a non-negative number'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { boardingSessionId } = req.body;
  const fareCharged = req.body.fareCharged == null ? 0 : Number(req.body.fareCharged);
  const userId = req.user.userId;

  try {
    const boarding = await prisma.boardingSession.findFirst({
      where: { id: boardingSessionId, userId },
      include: {
        tripSession: {
          include: {
            bus: true,
          },
        },
      },
    });

    if (!boarding) {
      return res.status(404).json({ error: 'Boarding session not found' });
    }

    let finalFareCharged = fareCharged;
    if (finalFareCharged === 0) {
      const fare = await prisma.fare.findFirst({
        where: {
          routeId: boarding.tripSession.bus.routeId,
          fromStopId: boarding.fromStopId,
          toStopId: boarding.toStopId,
        },
      });
      if (fare) {
        finalFareCharged =
          fare.basePrice +
          (boarding.tripSession.bus.type === 'AC' ? fare.acSurcharge : 0);
      }
    }

    const existingHistory = await prisma.journeyHistory.findFirst({
      where: {
        userId,
        fromStopId: boarding.fromStopId,
        toStopId: boarding.toStopId,
        busId: boarding.tripSession.busId,
        tripSessionId: boarding.tripSessionId,
      },
      orderBy: { travelledAt: 'desc' },
    });

    const history = existingHistory ?? (await prisma.journeyHistory.create({
      data: {
        userId,
        fromStopId: boarding.fromStopId,
        toStopId: boarding.toStopId,
        busId: boarding.tripSession.busId,
        tripSessionId: boarding.tripSessionId,
        fareCharged: finalFareCharged,
      },
    }));

    await prisma.boardingSession.update({
      where: { id: boardingSessionId },
      data: { isActive: false, lastVerifiedAt: new Date() },
    });

    res.json({
      ended: true,
      journeyHistoryId: history.id,
      boardingSessionId,
    });
  } catch (err) {
    console.error('[POST /api/trips/end-boarding]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
