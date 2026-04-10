const express = require('express');
const http = require('http');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { Server } = require('socket.io');
require('dotenv').config();

// ── Route imports ──────────────────────────────────────────────────────────────
const authRoutes  = require('./src/routes/auth');
const adminRoutes = require('./src/routes/admin');
const ownerRoutes = require('./src/routes/owner');
const driverRoutes = require('./src/routes/driver');
const tripRoutes  = require('./src/routes/trip');
// Placeholder route files (empty routers for now)
const userRoutes  = require('./src/routes/user.routes');

const app = express();
const server = http.createServer(app);

const io = new Server(server, {
  cors: {
    origin: '*', // Restrict in production
    methods: ['GET', 'POST'],
  },
});

app.set('io', io);

const PORT = process.env.PORT || 3000;

// ── Global Middleware ──────────────────────────────────────────────────────────
app.use(helmet());
app.use(cors());
app.use(express.json());

// ── Global Rate Limiter: 100 req / 15 min per IP ──────────────────────────────
const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many requests, please try again later.' },
});
app.use(globalLimiter);

// ── Health Check ───────────────────────────────────────────────────────────────
app.get('/health', (req, res) => {
  res.status(200).json({ status: 'ok', time: new Date().toISOString() });
});

// ── Route Mountings ────────────────────────────────────────────────────────────
app.use('/api/auth',  authRoutes);       // auth-rate-limited internally (10/15min)
app.use('/api/admin', adminRoutes);      // requires ADMIN JWT
app.use('/api/owner', ownerRoutes);      // requires BUS_OWNER JWT
app.use('/api/driver', driverRoutes);
app.use('/api/users', userRoutes);
app.use('/api/trips', tripRoutes);

// ── Socket.io ─────────────────────────────────────────────────────────────────
// ── Socket.io ─────────────────────────────────────────────────────────────────
io.on('connection', (socket) => {
  console.log('Client connected:', socket.id);

  socket.on('join-trip', ({ tripSessionId }) => {
    socket.join(`trip-${tripSessionId}`);
    console.log(`Socket ${socket.id} joined trip-${tripSessionId}`);
  });

  socket.on('location', (data) => {
    // Broadcast location to all clients tracking this trip route/bus
    // Depending on specific frontend needs, can broadcast to room or namespace
    io.to(`trip-${data.tripSessionId}`).emit('location_update', data);
  });

  socket.on('end', ({ tripSessionId }) => {
    socket.broadcast.to(`trip-${tripSessionId}`).emit('journey_ended', { tripSessionId });
  });

  socket.on('disconnect', () => {
    console.log('Client disconnected:', socket.id);
  });
});

// ── Start Server ───────────────────────────────────────────────────────────────
server.listen(PORT, () => {
  console.log(`Server running on port ${PORT}`);
});
