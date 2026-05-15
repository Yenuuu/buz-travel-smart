// Purpose: Implements bus device login, driver PIN verification, journey bookings, and passenger check-in APIs.
const express = require("express");
const argon2 = require("argon2");
const jwt = require("jsonwebtoken");
const { body, param, validationResult } = require("express-validator");
const prisma = require("../utils/prisma");
const router = express.Router();

const JWT_SECRET = process.env.JWT_SECRET;

function handleValidation(req, res) {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    res.status(422).json({ errors: errors.array() });
    return true;
  }
  return false;
}

function normalizeSeatPlan(plan) {
  const seats = Array.isArray(plan) ? plan : plan?.seats;
  if (!Array.isArray(seats)) return [];

  return seats
    .flat(Infinity)
    .map((seat) => {
      if (typeof seat === "string") return seat;
      if (seat && typeof seat === "object") {
        return seat.label ?? seat.seatNumber ?? seat.number ?? seat.name;
      }
      return null;
    })
    .filter((seat) => typeof seat === "string" && seat.trim().length > 0)
    .map((seat) => seat.trim());
}

function normalizeSeatPlanRows(plan) {
  const seats = Array.isArray(plan) ? plan : plan?.seats;
  if (!Array.isArray(seats)) return [];

  const rows = seats.every((row) => Array.isArray(row)) ? seats : [seats];
  return rows
    .map((row) =>
      row.map((seat) => {
        if (typeof seat === "string") return seat.trim();
        if (seat && typeof seat === "object") {
          return (
            seat.label ??
            seat.seatNumber ??
            seat.number ??
            seat.name ??
            ""
          )
            .toString()
            .trim();
        }
        return "";
      }),
    )
    .filter((row) => row.some((seat) => seat.length > 0));
}

function dayRange(date) {
  const start = new Date(date);
  start.setHours(0, 0, 0, 0);
  const end = new Date(date);
  end.setHours(23, 59, 59, 999);
  return { start, end };
}

function getBusSession(req) {
  const token =
    req.get("x-bus-session-token") ||
    req.get("x-bus-token") ||
    req.body?.busSessionToken ||
    req.query?.busSessionToken;

  if (!token) return null;

  try {
    const decoded = jwt.verify(token, JWT_SECRET);
    if (decoded?.type !== "busSession" || !decoded?.busId) return null;
    return decoded;
  } catch (_) {
    return null;
  }
}

async function verifyTripDriverAccess(req, res, tripId) {
  const session = getBusSession(req);
  if (!session) {
    res.status(401).json({ error: "Unauthorized bus session" });
    return null;
  }

  const driverId =
    req.get("x-driver-id") || req.body?.driverId || req.query?.driverId;
  if (!driverId) {
    res.status(401).json({ error: "Driver identity is required" });
    return null;
  }

  const trip = await prisma.tripSession.findUnique({
    where: { id: tripId },
    include: {
      bus: true,
      driver: { select: { id: true, name: true } },
    },
  });

  if (!trip || !trip.isActive) {
    res.status(404).json({ error: "Trip not active or found" });
    return null;
  }

  if (trip.busId !== session.busId || trip.driverId !== driverId) {
    res.status(403).json({ error: "Unauthorized driver for this trip" });
    return null;
  }

  const assignment = await prisma.busDriverAssignment.findFirst({
    where: { busId: trip.busId, driverId },
  });
  if (!assignment) {
    res.status(403).json({ error: "Driver is not assigned to this bus" });
    return null;
  }

  return trip;
}

function formatBooking(booking) {
  return {
    id: booking.id,
    bookingCode: booking.id.slice(0, 8).toUpperCase(),
    seatNumber: booking.seatNumber,
    passengerName: booking.user?.name ?? "Unknown Passenger",
    passengerPhone: booking.user?.phone ?? "",
    pickupLocation: booking.fromStop?.name ?? null,
    dropoffLocation: booking.toStop?.name ?? null,
    fromStopName: booking.fromStop?.name ?? null,
    toStopName: booking.toStop?.name ?? null,
    timeSlot: booking.timeSlot,
    travelDate: booking.travelDate,
    bookingStatus:
      booking.paymentStatus === "PAID" ? "CONFIRMED" : booking.paymentStatus,
    paymentStatus: booking.paymentStatus,
    checkInStatus: booking.checkedInAt ? "CHECKED_IN" : "PENDING",
    checkedInAt: booking.checkedInAt,
  };
}

// POST /api/driver/bus-login
router.post(
  "/bus-login",
  [
    body("busId").notEmpty().withMessage("busId is required"),
    body("password").notEmpty().withMessage("password is required"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { busId, password } = req.body;

    try {
      let busDevice = null;

      // Check if busId is a valid UUID before querying BusDevice
      const isUuid =
        /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
          busId,
        );

      if (isUuid) {
        try {
          busDevice = await prisma.busDevice.findUnique({
            where: { busId },
            include: { bus: { include: { route: true } } },
          });
        } catch (e) {
          // Log query error but continue
          console.error("[bus-login] UUID lookup failed:", e.message);
        }
      }

      // Fallback: try finding by plateNumber if UUID lookup failed or input wasn't UUID
      if (!busDevice) {
        const bus = await prisma.bus.findUnique({
          where: { plateNumber: busId },
        });
        if (bus) {
          busDevice = await prisma.busDevice.findUnique({
            where: { busId: bus.id },
            include: { bus: { include: { route: true } } },
          });
        }
      }

      if (!busDevice) {
        console.warn(
          `[Login Failure] Bus device not found for ID/Plate: "${busId}"`,
        );
        await argon2.hash("dummy");
        return res.status(401).json({ error: "Bus not found or invalid ID" });
      }

      const isValid = await argon2.verify(busDevice.passwordHash, password);
      if (!isValid) {
        console.warn(
          `[Login Failure] Incorrect password for Bus: "${busDevice.bus.plateNumber}"`,
        );
        return res.status(401).json({ error: "Incorrect bus password" });
      }

      const busSessionToken = jwt.sign(
        { busId: busDevice.busId, type: "busSession" },
        JWT_SECRET,
        { expiresIn: "8h" },
      );

      res.json({
        busInfo: {
          id: busDevice.bus.id,
          plateNumber: busDevice.bus.plateNumber,
          routeId: busDevice.bus.routeId,
          routeName: busDevice.bus.route.name,
        },
        busSessionToken,
      });
    } catch (error) {
      console.error("[POST /api/driver/bus-login]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// GET /api/driver/assigned-drivers/:busId
router.get(
  "/assigned-drivers/:busId",
  [param("busId").notEmpty().withMessage("busId is required")],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { busId } = req.params;

    try {
      const assignments = await prisma.busDriverAssignment.findMany({
        where: {
          busId,
          driver: {
            status: "APPROVED",
          },
        },
        include: {
          driver: {
            select: {
              id: true,
              name: true,
            },
          },
        },
      });

      const drivers = assignments.map((a) => a.driver);
      res.json(drivers);
    } catch (error) {
      console.error("[GET /api/driver/assigned-drivers/:busId]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// POST /api/driver/verify-pin
router.post(
  "/verify-pin",
  [
    body("driverId").notEmpty().withMessage("driverId is required"),
    body("pin").notEmpty().withMessage("pin is required"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { driverId, pin } = req.body;

    try {
      const driver = await prisma.driver.findUnique({
        where: { id: driverId },
      });

      if (!driver || driver.status !== "APPROVED") {
        await argon2.hash("dummy");
        return res.status(401).json({ error: "Invalid driver or PIN" });
      }

      const isValid = await argon2.verify(driver.pinHash, pin);
      if (!isValid) {
        return res.status(401).json({ error: "Invalid PIN" });
      }

      res.json({
        verified: true,
        driverName: driver.name,
      });
    } catch (error) {
      console.error("[POST /api/driver/verify-pin]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// GET /api/driver/trips/:tripId/bookings
router.get(
  "/trips/:tripId/bookings",
  [param("tripId").notEmpty().withMessage("tripId is required")],
  async (req, res) => {
    if (handleValidation(req, res)) return;

    const { tripId } = req.params;

    try {
      const trip = await verifyTripDriverAccess(req, res, tripId);
      if (!trip) return;

      const { start, end } = dayRange(trip.startedAt);
      const bookings = await prisma.seatBooking.findMany({
        where: {
          busId: trip.busId,
          paymentStatus: "PAID",
          travelDate: { gte: start, lte: end },
        },
        orderBy: [{ seatNumber: "asc" }, { createdAt: "asc" }],
        include: {
          user: { select: { id: true, name: true, phone: true } },
          fromStop: { select: { id: true, name: true } },
          toStop: { select: { id: true, name: true } },
        },
      });

      let seatLayout = [];
      let seatLayoutRows = [];
      try {
        if (trip.bus.seatPlanJson) {
          const parsedSeatPlan = JSON.parse(trip.bus.seatPlanJson);
          seatLayout = normalizeSeatPlan(parsedSeatPlan);
          seatLayoutRows = normalizeSeatPlanRows(parsedSeatPlan);
        }
      } catch (_) {
        seatLayout = [];
        seatLayoutRows = [];
      }

      res.json({
        trip: {
          id: trip.id,
          busId: trip.busId,
          plateNumber: trip.bus.plateNumber,
          driverId: trip.driverId,
          driverName: trip.driver.name,
          startedAt: trip.startedAt,
        },
        seatLayout,
        seatLayoutRows,
        bookings: bookings.map(formatBooking),
      });
    } catch (error) {
      console.error("[GET /api/driver/trips/:tripId/bookings]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// PATCH /api/driver/bookings/:bookingId/check-in
router.patch(
  "/bookings/:bookingId/check-in",
  [
    param("bookingId").notEmpty().withMessage("bookingId is required"),
    body("tripId").notEmpty().withMessage("tripId is required"),
  ],
  async (req, res) => {
    if (handleValidation(req, res)) return;

    const { bookingId } = req.params;
    const { tripId } = req.body;

    try {
      const trip = await verifyTripDriverAccess(req, res, tripId);
      if (!trip) return;

      const { start, end } = dayRange(trip.startedAt);
      const booking = await prisma.seatBooking.findFirst({
        where: {
          id: bookingId,
          busId: trip.busId,
          paymentStatus: "PAID",
          travelDate: { gte: start, lte: end },
        },
        include: {
          user: { select: { id: true, name: true, phone: true } },
          fromStop: { select: { id: true, name: true } },
          toStop: { select: { id: true, name: true } },
        },
      });

      if (!booking) {
        return res
          .status(404)
          .json({ error: "Booking not found for this active trip" });
      }

      if (booking.checkedInAt) {
        return res.status(409).json({ error: "Booking already checked in" });
      }

      const updated = await prisma.seatBooking.update({
        where: { id: bookingId },
        data: { checkedInAt: new Date() },
        include: {
          user: { select: { id: true, name: true, phone: true } },
          fromStop: { select: { id: true, name: true } },
          toStop: { select: { id: true, name: true } },
        },
      });

      res.json({
        message: "Passenger checked in",
        booking: formatBooking(updated),
      });
    } catch (error) {
      console.error("[PATCH /api/driver/bookings/:bookingId/check-in]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

module.exports = router;
