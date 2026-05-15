// Purpose: Implements journey history and passenger rating or feedback APIs.
const express = require("express");
const { body, param, validationResult } = require("express-validator");
const prisma = require("../utils/prisma");
const { verifyToken } = require("../middleware/auth");

const router = express.Router();

// All history routes require authentication
router.use(verifyToken);

// POST /api/history
// Creates a JourneyHistory record after a completed trip
// Body: { fromStopId, toStopId, busId, tripSessionId, fareCharged }
router.post(
  "/",
  [
    body("fromStopId").notEmpty().withMessage("fromStopId is required"),
    body("toStopId").notEmpty().withMessage("toStopId is required"),
    body("busId").notEmpty().withMessage("busId is required"),
    body("tripSessionId").notEmpty().withMessage("tripSessionId is required"),
    body("fareCharged")
      .isFloat({ min: 0 })
      .withMessage("fareCharged must be a non-negative number"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { fromStopId, toStopId, busId, tripSessionId, fareCharged } =
      req.body;
    const userId = req.user.userId;

    try {
      const history = await prisma.journeyHistory.create({
        data: {
          userId,
          fromStopId,
          toStopId,
          busId,
          tripSessionId,
          fareCharged,
        },
      });
      // Enrich with stop/bus names
      const [fromStop, toStop, bus] = await Promise.all([
        prisma.stop.findUnique({
          where: { id: fromStopId },
          select: { name: true },
        }),
        prisma.stop.findUnique({
          where: { id: toStopId },
          select: { name: true },
        }),
        prisma.bus.findUnique({
          where: { id: busId },
          select: { plateNumber: true, type: true },
        }),
      ]);
      res.status(201).json({ ...history, fromStop, toStop, bus });
    } catch (err) {
      console.error("[POST /api/history]", err.message);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// GET /api/history/mine
// Returns the authenticated user's journey history, newest first
router.get("/mine", async (req, res) => {
  const userId = req.user.userId;
  try {
    const history = await prisma.journeyHistory.findMany({
      where: { userId },
      orderBy: { travelledAt: "desc" },
    });
    // Enrich with stop/bus names
    const enriched = await Promise.all(
      history.map(async (h) => {
        const [fromStop, toStop, bus] = await Promise.all([
          prisma.stop.findUnique({
            where: { id: h.fromStopId },
            select: { name: true },
          }),
          prisma.stop.findUnique({
            where: { id: h.toStopId },
            select: { name: true },
          }),
          prisma.bus.findUnique({
            where: { id: h.busId },
            select: { plateNumber: true, type: true },
          }),
        ]);
        return { ...h, createdAt: h.travelledAt, fromStop, toStop, bus };
      }),
    );
    res.json(enriched);
  } catch (err) {
    console.error("[GET /api/history/mine]", err.message);
    res.status(500).json({ error: "Internal server error" });
  }
});

// PATCH /api/history/:id/rate
// Accepts: { rating: 1-5, feedback?: string }
// Updates the JourneyHistory with a rating + optional feedback
router.patch(
  "/:id/rate",
  [
    param("id").notEmpty(),
    body("rating")
      .isInt({ min: 1, max: 5 })
      .withMessage("rating must be between 1 and 5"),
    body("feedback").optional().isString().trim(),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { id } = req.params;
    const { rating, feedback } = req.body;
    const userId = req.user.userId;

    try {
      const record = await prisma.journeyHistory.findFirst({
        where: { id, userId }, // Ensure ownership
      });
      if (!record)
        return res
          .status(404)
          .json({ error: "Journey history record not found" });

      const updated = await prisma.journeyHistory.update({
        where: { id },
        data: { rating, feedback: feedback ?? null },
      });
      res.json(updated);
    } catch (err) {
      console.error("[PATCH /api/history/:id/rate]", err.message);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

module.exports = router;
