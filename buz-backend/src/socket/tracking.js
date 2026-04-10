const { PrismaClient } = require('../../generated/prisma');

const prisma = new PrismaClient();

/**
 * Haversine formula — returns distance in metres between two lat/lng points.
 */
function haversine(lat1, lon1, lat2, lon2) {
  const R = 6371000; // Earth radius in metres
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLon = (lon2 - lon1) * Math.PI / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * Attach all real-time tracking Socket.io event handlers to the io instance.
 * Called once from server.js after io is created.
 */
function registerTrackingHandlers(io) {
  io.on('connection', (socket) => {
    console.log(`Client connected: ${socket.id}`);

    // ── join-trip ──────────────────────────────────────────────────────────────
    // Client: { tripSessionId }
    socket.on('join-trip', ({ tripSessionId }) => {
      if (!tripSessionId) return;
      socket.join(`trip-${tripSessionId}`);
      console.log(`Socket ${socket.id} joined room trip-${tripSessionId}`);
    });

    // ── location ───────────────────────────────────────────────────────────────
    // Client: { tripSessionId, latitude, longitude, speed, timestamp }
    socket.on('location', async (data) => {
      const { tripSessionId, latitude, longitude, speed, timestamp } = data;

      if (!tripSessionId || latitude == null || longitude == null) return;

      try {
        // Validate: TripSession exists and is active
        const session = await prisma.tripSession.findFirst({
          where: { id: tripSessionId, isActive: true },
        });

        if (!session) {
          socket.emit('error', { message: 'Trip session not found or not active' });
          return;
        }

        // Persist latest coordinates + speed to DB
        await prisma.tripSession.update({
          where: { id: tripSessionId },
          data: {
            currentLatitude: latitude,
            currentLongitude: longitude,
            currentSpeedKmh: speed ?? 0,
          },
        });

        // Broadcast to all clients subscribed to this trip room
        io.to(`trip-${tripSessionId}`).emit('location_update', {
          type: 'location',
          tripSessionId,
          latitude,
          longitude,
          speedKmh: speed ?? 0,
          timestamp: timestamp ?? new Date().toISOString(),
        });

      } catch (err) {
        console.error(`[socket:location] Error for trip ${tripSessionId}:`, err.message);
      }
    });

    // ── end ────────────────────────────────────────────────────────────────────
    // Client: { tripSessionId }
    socket.on('end', async ({ tripSessionId }) => {
      if (!tripSessionId) return;

      try {
        await prisma.tripSession.update({
          where: { id: tripSessionId },
          data: { isActive: false, endedAt: new Date() },
        });

        io.to(`trip-${tripSessionId}`).emit('journey_ended', {
          type: 'journey_ended',
          tripSessionId,
        });

        console.log(`Trip ${tripSessionId} ended via socket`);
      } catch (err) {
        console.error(`[socket:end] Error ending trip ${tripSessionId}:`, err.message);
      }
    });

    // ── disconnect ─────────────────────────────────────────────────────────────
    socket.on('disconnect', (reason) => {
      console.log(`Client disconnected: ${socket.id} (${reason})`);
    });
  });
}

module.exports = { registerTrackingHandlers, haversine };
