// Purpose: Implements bus owner APIs for registering buses, drivers, and assignments.
const express = require("express");
const { body, validationResult } = require("express-validator");
const argon2 = require("argon2");
const prisma = require("../utils/prisma");
const { verifyToken, requireRole } = require("../middleware/auth");

const router = express.Router();

// Middleware for all owner routes
router.use(verifyToken);
router.use(requireRole("BUS_OWNER"));

// GET /api/owner/routes (Helper for registration dropdown)
router.get("/routes", async (req, res) => {
  try {
    const routes = await prisma.route.findMany({
      orderBy: { routeNumber: "asc" },
    });
    res.json(routes);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// POST /api/owner/register-bus
router.post(
  "/register-bus",
  [
    body("plateNumber").notEmpty().withMessage("Plate number is required"),
    body("type").isIn(["AC", "NON_AC"]).withMessage("Invalid bus type"),
    body("routeId").notEmpty().withMessage("Route ID is required"),
    body("seatBookingEnabled").isBoolean(),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const {
      plateNumber,
      type,
      routeId,
      seatBookingEnabled,
      seatPlanJson,
      timeSlots,
    } = req.body;

    try {
      const bus = await prisma.bus.create({
        data: {
          busOwnerId: req.user.userId,
          plateNumber,
          type,
          routeId,
          seatBookingEnabled,
          seatPlanJson: seatBookingEnabled
            ? JSON.stringify(seatPlanJson)
            : null,
          timeSlots: timeSlots ? JSON.stringify(timeSlots) : null,
          status: "PENDING",
        },
      });
      res.status(201).json(bus);
    } catch (err) {
      res.status(500).json({ error: err.message });
    }
  },
);

// POST /api/owner/register-driver
router.post(
  "/register-driver",
  [
    body("name").notEmpty(),
    body("nicNumber").notEmpty(),
    body("nicImageUrl").notEmpty().withMessage("NIC front image is required"),
    body("nicBackImageUrl")
      .notEmpty()
      .withMessage("NIC back image is required"),
    body("licenseImageUrl")
      .notEmpty()
      .withMessage("License front image is required"),
    body("licenseBackImageUrl")
      .notEmpty()
      .withMessage("License back image is required"),
    body("pin").isLength({ min: 4, max: 4 }).isNumeric(),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const {
      name,
      nicNumber,
      nicImageUrl,
      nicBackImageUrl,
      licenseImageUrl,
      licenseBackImageUrl,
      pin,
    } = req.body;

    try {
      const pinHash = await argon2.hash(pin);
      const driver = await prisma.driver.create({
        data: {
          busOwnerId: req.user.userId,
          name,
          nicNumber,
          nicImageUrl,
          nicBackImageUrl,
          licenseImageUrl,
          licenseBackImageUrl,
          pinHash,
          status: "PENDING",
        },
      });
      res.status(201).json(driver);
    } catch (err) {
      res.status(500).json({ error: err.message });
    }
  },
);

// POST /api/owner/assign-driver
router.post(
  "/assign-driver",
  [body("busId").notEmpty(), body("driverId").notEmpty()],
  async (req, res) => {
    const { busId, driverId } = req.body;

    try {
      const bus = await prisma.bus.findFirst({
        where: { id: busId, busOwnerId: req.user.userId, status: "APPROVED" },
      });
      const driver = await prisma.driver.findFirst({
        where: {
          id: driverId,
          busOwnerId: req.user.userId,
          status: "APPROVED",
        },
      });

      if (!bus || !driver) {
        return res
          .status(400)
          .json({
            error: "Both bus and driver must be APPROVED and belong to you.",
          });
      }

      const assignment = await prisma.busDriverAssignment.create({
        data: { busId, driverId },
      });
      res.status(201).json(assignment);
    } catch (err) {
      res.status(500).json({ error: err.message });
    }
  },
);

// GET /api/owner/my-buses
router.get("/my-buses", async (req, res) => {
  try {
    const buses = await prisma.bus.findMany({
      where: { busOwnerId: req.user.userId },
      include: { route: { select: { name: true, routeNumber: true } } },
    });
    res.json(buses);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// GET /api/owner/my-drivers
router.get("/my-drivers", async (req, res) => {
  try {
    const drivers = await prisma.driver.findMany({
      where: { busOwnerId: req.user.userId },
    });
    res.json(drivers);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

module.exports = router;
