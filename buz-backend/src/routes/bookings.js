const express = require('express');
const crypto = require('crypto');
const { body, query, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const { verifyToken, requireRole } = require('../middleware/auth');

const router = express.Router();

// All booking routes require passenger authentication
router.use(verifyToken);
router.use(requireRole('PASSENGER'));

const MAX_TICKETS_PER_RESERVATION = 5;
const BOOKING_WINDOW_DAYS = 3;

function bookingWindow() {
  const now = new Date();
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const end = new Date(start);
  end.setDate(end.getDate() + BOOKING_WINDOW_DAYS);
  end.setHours(23, 59, 59, 999);
  return { start, end };
}

function dateRangeForBooking(date) {
  const parsedDate = new Date(date);
  const startOfDay = new Date(parsedDate);
  startOfDay.setHours(0, 0, 0, 0);
  const endOfDay = new Date(parsedDate);
  endOfDay.setHours(23, 59, 59, 999);
  return { parsedDate, startOfDay, endOfDay };
}

function validateBookingDate(date) {
  const { parsedDate, startOfDay, endOfDay } = dateRangeForBooking(date);
  if (Number.isNaN(parsedDate.getTime())) {
    return { error: 'Valid booking date is required' };
  }

  const window = bookingWindow();
  if (endOfDay < window.start || startOfDay > window.end) {
    return { error: 'Booking date must be from today to 3 days ahead' };
  }

  return { parsedDate, startOfDay, endOfDay };
}

function normalizeRequestedSeats(body) {
  if (Array.isArray(body.seatNumbers)) {
    return body.seatNumbers.map((seat) => seat.toString().trim()).filter(Boolean);
  }
  if (body.seatNumber) return [body.seatNumber.toString().trim()].filter(Boolean);
  return [];
}

function normalizeSeatPlan(plan) {
  const seats = Array.isArray(plan) ? plan : plan?.seats;
  if (!Array.isArray(seats)) return [];

  return seats
    .flat(Infinity)
    .map((seat) => {
      if (typeof seat === 'string') return seat;
      if (seat && typeof seat === 'object') {
        return seat.label ?? seat.seatNumber ?? seat.number ?? seat.name;
      }
      return null;
    })
    .filter((seat) => typeof seat === 'string' && seat.trim().length > 0)
    .map((seat) => seat.trim());
}

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/bookings/search
// Search for buses enabling seat booking that serve the destination stop
// ─────────────────────────────────────────────────────────────────────────────
router.get('/search', [
  query('date').isISO8601().withMessage('Valid date is required'),
  query('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { toStopId, date } = req.query;

  try {
    const dateValidation = validateBookingDate(date);
    if (dateValidation.error) {
      return res.status(400).json({ error: dateValidation.error });
    }

    const buses = await prisma.bus.findMany({
      where: {
        status: 'APPROVED',
        seatBookingEnabled: true,
        route: {
          stops: {
            some: { id: toStopId },
          },
        },
      },
      include: {
        route: {
          include: {
            stops: {
              orderBy: { sequence: 'asc' },
            },
            fares: true,
          },
        },
      },
    });

    const results = buses.map(bus => {
      let timeSlots = [];
      try {
        timeSlots = bus.timeSlots ? JSON.parse(bus.timeSlots) : [];
      } catch (e) {
        timeSlots = [];
      }
      const firstStop = bus.route.stops[0];
      const toStop = bus.route.stops.find((stop) => stop.id === toStopId);
      const fareRecord = bus.route.fares.find((fare) =>
        fare.fromStopId === firstStop?.id && fare.toStopId === toStopId
      );
      const fare = fareRecord
        ? fareRecord.basePrice + (bus.type === 'AC' ? fareRecord.acSurcharge : 0)
        : 0;
      return {
        busId: bus.id,
        plateNumber: bus.plateNumber,
        type: bus.type,
        routeNumber: bus.route.routeNumber,
        routeName: bus.route.name,
        firstStopId: firstStop?.id,
        firstStopName: firstStop?.name,
        toStopName: toStop?.name,
        fare,
        timeSlots,
      };
    });

    res.json(results);
  } catch (err) {
    console.error('[GET /api/bookings/search]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/bookings/seats/:busId
// Returns available and booked seats for a bus on a specific date and time slot
// ─────────────────────────────────────────────────────────────────────────────
router.get('/seats/:busId', [
  query('date').isISO8601().withMessage('Valid date is required'),
  query('timeSlot').notEmpty().withMessage('timeSlot is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { busId } = req.params;
  const { date, timeSlot } = req.query;

  try {
    const bus = await prisma.bus.findUnique({
      where: { id: busId },
    });

    if (!bus) return res.status(404).json({ error: 'Bus not found' });
    if (!bus.seatPlanJson) return res.json([]);

    let seatPlan = [];
    try {
      seatPlan = JSON.parse(bus.seatPlanJson); // Assumed array of strings e.g. ["1","2","3"...] or objects {label: "1"}
    } catch (e) {
      return res.json([]);
    }

    const allSeats = normalizeSeatPlan(seatPlan);

    const dateValidation = validateBookingDate(date);
    if (dateValidation.error) {
      return res.status(400).json({ error: dateValidation.error });
    }

    const reservedBookings = await prisma.seatBooking.findMany({
      where: {
        busId,
        timeSlot,
        travelDate: {
          gte: dateValidation.startOfDay,
          lte: dateValidation.endOfDay,
        },
        paymentStatus: { in: ['PENDING', 'PAID'] },
      },
      select: { seatNumber: true },
    });

    const bookedSeatNumbers = new Set(reservedBookings.map(b => b.seatNumber));

    const result = allSeats.map(seatLabel => ({
      seatNumber: seatLabel,
      status: bookedSeatNumbers.has(seatLabel) ? 'BOOKED' : 'AVAILABLE',
    }));

    res.json(result);
  } catch (err) {
    console.error('[GET /api/bookings/seats/:busId]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/bookings/reserve
// Creates a PENDING seat booking (validates fromStop is sequence 1)
// ─────────────────────────────────────────────────────────────────────────────
router.post('/reserve', [
  body('busId').notEmpty().withMessage('busId is required'),
  body('seatNumber').optional().notEmpty().withMessage('seatNumber is required'),
  body('seatNumbers').optional().isArray({ min: 1, max: MAX_TICKETS_PER_RESERVATION })
    .withMessage('You can reserve 1 to 5 tickets only.'),
  body('ticketCount').optional().isInt({ min: 1, max: MAX_TICKETS_PER_RESERVATION })
    .withMessage('You can reserve 1 to 5 tickets only.'),
  body('travelDate').isISO8601().withMessage('Valid travelDate is required'),
  body('timeSlot').notEmpty().withMessage('timeSlot is required'),
  body('fromStopId').notEmpty().withMessage('fromStopId is required'),
  body('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { busId, travelDate, timeSlot, fromStopId, toStopId } = req.body;
  const seatNumbers = [...new Set(normalizeRequestedSeats(req.body))];
  const ticketCount = Number(req.body.ticketCount ?? seatNumbers.length);
  const userId = req.user.userId;

  if (seatNumbers.length < 1 || seatNumbers.length > MAX_TICKETS_PER_RESERVATION || ticketCount !== seatNumbers.length) {
    return res.status(400).json({ error: 'You can reserve 1 to 5 tickets only.' });
  }

  try {
    const bus = await prisma.bus.findUnique({
      where: { id: busId },
      include: {
        route: {
          include: {
            stops: {
              orderBy: { sequence: 'asc' },
            },
          },
        },
      },
    });

    if (!bus) return res.status(404).json({ error: 'Bus not found' });
    if (!bus.seatBookingEnabled) {
      return res.status(400).json({ error: 'Seat booking is not enabled for this bus' });
    }

    let timeSlots = [];
    try {
      timeSlots = bus.timeSlots ? JSON.parse(bus.timeSlots) : [];
    } catch (_) {
      timeSlots = [];
    }
    if (!timeSlots.includes(timeSlot)) {
      return res.status(400).json({ error: 'Invalid time slot for this bus' });
    }

    let seatLayout = [];
    try {
      seatLayout = normalizeSeatPlan(bus.seatPlanJson ? JSON.parse(bus.seatPlanJson) : []);
    } catch (_) {
      seatLayout = [];
    }
    if (seatLayout.length > 0) {
      const invalidSeats = seatNumbers.filter((seat) => !seatLayout.includes(seat));
      if (invalidSeats.length > 0) {
        return res.status(400).json({ error: `Invalid seat selection: ${invalidSeats.join(', ')}` });
      }
    }

    const fromStop = bus.route.stops.find((stop) => stop.id === fromStopId);
    const toStop = bus.route.stops.find((stop) => stop.id === toStopId);
    if (!fromStop || !toStop) {
      return res.status(400).json({
        error: 'Selected stops are not on this bus route',
      });
    }
    if (fromStop.sequence >= toStop.sequence) {
      return res.status(400).json({
        error: 'Destination must be after the boarding stop',
      });
    }

    const dateValidation = validateBookingDate(travelDate);
    if (dateValidation.error) {
      return res.status(400).json({ error: dateValidation.error });
    }

    // Check availability
    const existing = await prisma.seatBooking.findMany({
      where: {
        busId,
        seatNumber: { in: seatNumbers },
        timeSlot,
        travelDate: { gte: dateValidation.startOfDay, lte: dateValidation.endOfDay },
        paymentStatus: { in: ['PENDING', 'PAID'] },
      },
    });

    if (existing.length > 0) {
      const unavailable = existing.map((booking) => booking.seatNumber);
      const availableCount = Math.max(0, seatLayout.length - existing.length);
      return res.status(409).json({
        error: unavailable.length === seatNumbers.length
          ? 'Selected seats are already booked or reserved'
          : `Only ${availableCount} seats are available for this trip.`,
        unavailableSeats: unavailable,
      });
    }

    const bookingGroupId = crypto.randomUUID();
    const bookings = await prisma.$transaction(async (tx) => {
      const stillReserved = await tx.seatBooking.findMany({
        where: {
          busId,
          seatNumber: { in: seatNumbers },
          timeSlot,
          travelDate: {
            gte: dateValidation.startOfDay,
            lte: dateValidation.endOfDay,
          },
          paymentStatus: { in: ['PENDING', 'PAID'] },
        },
        select: { seatNumber: true },
      });

      if (stillReserved.length > 0) {
        const error = new Error('Selected seats are already booked or reserved');
        error.code = 'SEATS_UNAVAILABLE';
        error.unavailableSeats = stillReserved.map((booking) => booking.seatNumber);
        throw error;
      }

      const created = [];
      for (const seatNumber of seatNumbers) {
        created.push(await tx.seatBooking.create({
          data: {
            userId,
            busId,
            seatNumber,
            travelDate: dateValidation.startOfDay,
            timeSlot,
            fromStopId,
            toStopId,
            bookingGroupId,
            paymentStatus: 'PENDING',
          },
        }));
      }
      return created;
    });

    res.status(201).json({
      bookingId: bookings[0].id,
      bookingIds: bookings.map((booking) => booking.id),
      bookingGroupId,
      ticketCount: bookings.length,
      seatNumbers: bookings.map((booking) => booking.seatNumber),
    });
  } catch (err) {
    if (err.code === 'SEATS_UNAVAILABLE' || err.code === 'P2002') {
      return res.status(409).json({
        error: 'Selected seats are already booked or reserved',
        unavailableSeats: err.unavailableSeats,
      });
    }
    console.error('[POST /api/bookings/reserve]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/bookings/pay/:bookingId
// Dummy payment execution
// ─────────────────────────────────────────────────────────────────────────────
router.post('/pay/:bookingId', async (req, res) => {
  const { bookingId } = req.params;
  const userId = req.user.userId;

  try {
    const booking = await prisma.seatBooking.findFirst({
      where: { id: bookingId, userId },
    });

    if (!booking) return res.status(404).json({ error: 'Booking not found' });
    if (booking.paymentStatus === 'PAID') {
      return res.status(400).json({ error: 'Booking is already paid' });
    }

    // Mark as PAID
    await prisma.seatBooking.update({
      where: { id: bookingId },
      data: { paymentStatus: 'PAID' },
    });

    // Generate random confirmation number
    const rand = Math.floor(Math.random() * 100000000).toString().padStart(8, '0');
    
    res.json({
      success: true,
      confirmationNumber: `BUZ-${rand}`,
    });
  } catch (err) {
    console.error('[POST /api/bookings/pay]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/bookings/my-bookings
// Returns users upcoming and past bookings
// ─────────────────────────────────────────────────────────────────────────────
router.get('/my-bookings', async (req, res) => {
  const userId = req.user.userId;

  try {
    const bookings = await prisma.seatBooking.findMany({
      where: { userId, paymentStatus: 'PAID' },
      orderBy: { travelDate: 'desc' },
      include: {
        bus: {
          include: { route: true },
        },
      },
    });

    // Enrich stops
    const enriched = await Promise.all(bookings.map(async (b) => {
      const fromStop = await prisma.stop.findUnique({ where: { id: b.fromStopId } });
      const toStop = await prisma.stop.findUnique({ where: { id: b.toStopId } });

      return {
        ...b,
        fromStop: { name: fromStop?.name || 'Unknown' },
        toStop: { name: toStop?.name || 'Unknown' },
      };
    }));

    res.json(enriched);
  } catch (err) {
    console.error('[GET /api/bookings/my-bookings]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
