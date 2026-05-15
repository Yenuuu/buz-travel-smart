// Purpose: Keeps legacy trip start/end endpoints used by older integrations.
const express = require("express");
const { body, validationResult } = require("express-validator");
const { PrismaClient } = require("../../generated/prisma");

const router = express.Router();
const prisma = new PrismaClient();

// POST /api/trips/start
router.post(
  "/start",
  [
    body("busId").notEmpty().withMessage("busId is required"),
    body("driverId").notEmpty().withMessage("driverId is required"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { busId, driverId } = req.body;

    try {
      const tripSession = await prisma.tripSession.create({
        data: {
          busId,
          driverId,
          isActive: true,
          startedAt: new Date(),
        },
      });

      res.json({ tripSessionId: tripSession.id });
    } catch (error) {
      console.error("[POST /api/trips/start]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// POST /api/trips/end
router.post(
  "/end",
  [body("tripSessionId").notEmpty().withMessage("tripSessionId is required")],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { tripSessionId } = req.body;

    try {
      const tripSession = await prisma.tripSession.update({
        where: { id: tripSessionId },
        data: {
          isActive: false,
          endedAt: new Date(),
        },
      });

      // Broadcast journey_ended event via Socket.io
      const io = req.app.get("io");
      if (io) {
        io.to(`trip-${tripSessionId}`).emit("journey_ended", { tripSessionId });
      }

      res.json({ ended: true });
    } catch (error) {
      console.error("[POST /api/trips/end]", error);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

module.exports = router;
