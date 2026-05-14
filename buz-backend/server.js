const express = require('express');
const http = require('http');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { Server } = require('socket.io');
require('dotenv').config();
const { startAdbReverseKeeper } = require('./src/utils/adbReverse');

// ── Socket handlers ───────────────────────────────────────────────────────────
const { registerTrackingHandlers } = require('./src/socket/tracking');

// ── Route imports ─────────────────────────────────────────────────────────────
const authRoutes    = require('./src/routes/auth');
const adminRoutes   = require('./src/routes/admin');
const ownerRoutes   = require('./src/routes/owner');
const driverRoutes  = require('./src/routes/driver');
const tripRoutes    = require('./src/routes/trips');
const searchRoutes  = require('./src/routes/search');
const bookingRoutes = require('./src/routes/bookings');
const safetyRoutes  = require('./src/routes/safety');
const chatbotRoutes = require('./src/routes/chatbot');
const historyRoutes = require('./src/routes/history');

// ── App & HTTP server ─────────────────────────────────────────────────────────
const app    = express();
const server = http.createServer(app);

// ── Socket.io ─────────────────────────────────────────────────────────────────
const io = new Server(server, {
  cors: {
    origin: '*',
    methods: ['GET', 'POST', 'PATCH', 'DELETE'],
  },
});

// Make io accessible in route handlers via req.app.get('io')
app.set('io', io);

// Attach all real-time tracking handlers (join-trip, location, end, disconnect)
registerTrackingHandlers(io);

// ── Config ────────────────────────────────────────────────────────────────────
const PORT = process.env.PORT || 3000;

// ── Global Middleware ─────────────────────────────────────────────────────────
app.use(helmet());
app.use(cors({ origin: '*', methods: ['GET', 'POST', 'PATCH', 'DELETE'] }));
app.use(express.json({ limit: '10mb' }));

// ── Global Rate Limiter: 100 req / 15 min per IP ─────────────────────────────
const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
  skip: () => process.env.NODE_ENV === 'test',
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many requests, please try again later.' },
});
app.use(globalLimiter);

// ── Health Check ──────────────────────────────────────────────────────────────
app.get('/health', (req, res) => {
  res.status(200).json({ status: 'ok', time: new Date().toISOString() });
});

// ── Route Mountings ───────────────────────────────────────────────────────────
app.use('/api/auth',     authRoutes);
app.use('/api/admin',    adminRoutes);
app.use('/api/owner',    ownerRoutes);
app.use('/api/driver',   driverRoutes);
app.use('/api/trips',    tripRoutes);
app.use('/api/search',   searchRoutes);
app.use('/api/bookings', bookingRoutes);
app.use('/api/safety',   safetyRoutes);
app.use('/api/chatbot',  chatbotRoutes);
app.use('/api/history',  historyRoutes);

// ── Error Handlers ────────────────────────────────────────────────────────────
// 404 handler for unknown routes
app.use((req, res) => {
  res.status(404).json({ error: 'Route not found' });
});

// Global error handler
app.use((err, req, res, next) => {
  console.error(err.stack);
  res.status(500).json({ error: 'Internal server error' });
});

// ── Start Server ──────────────────────────────────────────────────────────────
server.on('error', (err) => {
  if (err.code === 'EADDRINUSE') {
    console.error(
      `Port ${PORT} is already in use. Stop the existing server or set PORT to a different value in .env.`
    );
    process.exit(1);
  }

  throw err;
});

function startServer(port = PORT) {
  startAdbReverseKeeper(port.toString());
  return server.listen(port, () => {
    console.log(`BuZ server running on port ${port}`);
  });
}

if (require.main === module) {
  startServer();
}

module.exports = { app, server, startServer };
