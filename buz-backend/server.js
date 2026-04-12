const express = require('express');
const http = require('http');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { Server } = require('socket.io');
require('dotenv').config();

// ── Socket handlers ───────────────────────────────────────────────────────────
const { registerTrackingHandlers } = require('./src/socket/tracking');

// ── Route imports ─────────────────────────────────────────────────────────────
const authRoutes   = require('./src/routes/auth');
const adminRoutes  = require('./src/routes/admin');
const ownerRoutes  = require('./src/routes/owner');
const driverRoutes = require('./src/routes/driver');
const tripsRoutes  = require('./src/routes/trips');   // full trips router (replaces trip.js)
// Placeholder route files (empty routers for now)
const userRoutes   = require('./src/routes/user.routes');
const searchRoutes = require('./src/routes/search');     // passenger bus/stop search
const historyRoutes = require('./src/routes/history');   // journey history
const safetyRoutes = require('./src/routes/safety');     // safety, SOS, complaints
const bookingsRoutes = require('./src/routes/bookings'); // seat bookings
const chatbotRoutes = require('./src/routes/chatbot');   // chatbot route

// ── App & HTTP server ─────────────────────────────────────────────────────────
const app    = express();
const server = http.createServer(app);

// ── Socket.io ─────────────────────────────────────────────────────────────────
const io = new Server(server, {
  cors: {
    origin: '*', // Restrict in production
    methods: ['GET', 'POST'],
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
app.use(cors());
app.use(express.json());

// ── Global Rate Limiter: 100 req / 15 min per IP ─────────────────────────────
const globalLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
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
app.use('/api/auth',   authRoutes);    // auth-rate-limited internally (10/15min)
app.use('/api/admin',  adminRoutes);   // requires ADMIN JWT
app.use('/api/owner',  ownerRoutes);   // requires BUS_OWNER JWT
app.use('/api/driver', driverRoutes);  // no auth — uses bus device credentials
app.use('/api/trips',   tripsRoutes);   // trip sessions + geofencing
app.use('/api/search',  searchRoutes);  // passenger search: stops, nearest, buses
app.use('/api/history', historyRoutes); // journey history
app.use('/api/safety',  safetyRoutes);  // safety features
app.use('/api/bookings', bookingsRoutes); // seat bookings
app.use('/api/chatbot', chatbotRoutes);  // chatbot
app.use('/api/users',   userRoutes);    // placeholder

// ── Start Server ──────────────────────────────────────────────────────────────
server.listen(PORT, () => {
  console.log(`🚌 BuZ server running on port ${PORT}`);
});
