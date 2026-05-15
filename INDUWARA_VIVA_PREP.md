# Induwara Wijayarathne - Technical Viva Prep

## Your Ownership Area

Backend APIs, system architecture, integration, WebSocket live tracking, location ingestion, and local environment setup.

Your strongest one-line ownership statement:

> My main responsibility was building and integrating the backend layer that connects the Flutter application, PostgreSQL database, and real-time tracking flow. I handled the Express API structure, authentication-related API endpoints, owner bus and driver registration APIs, Socket.IO tracking handlers, and integration/debugging between frontend, backend, and database.

## 2-Minute Architecture Explanation

BuZ Travel Smart uses a client-server real-time architecture.

The frontend is a Flutter application. It communicates with the backend using REST APIs for normal request-response features such as registration, login, bus registration, driver registration, searching, booking, and safety actions.

The backend is a Node.js Express server. It exposes route groups under `/api/auth`, `/api/owner`, `/api/admin`, `/api/driver`, `/api/trips`, `/api/search`, `/api/bookings`, `/api/safety`, `/api/chatbot`, and `/api/history`. The backend uses Prisma as the ORM layer to access PostgreSQL.

For real-time bus tracking, the same HTTP server also runs a Socket.IO server. Driver or bus-device clients send live GPS coordinates through socket events, and passenger clients join trip-specific socket rooms. When the backend receives a location update, it validates that the trip session is active, updates the latest coordinates in the database, and broadcasts the update to all clients subscribed to that trip.

The system therefore uses REST APIs for transactional operations and WebSockets for continuous real-time location streaming.

## Code Walkthrough Map

Open these files before the viva and keep them ready:

- `buz-backend/server.js`
  - Express app setup
  - HTTP server creation
  - Socket.IO setup
  - global middleware
  - route mounting
  - server startup

- `buz-backend/src/socket/tracking.js`
  - `join-trip`
  - `location`
  - `heartbeat`
  - `end`
  - `journey_ended`

- `buz-backend/src/routes/auth.js`
  - passenger and bus owner registration
  - login
  - email verification
  - forgot/reset password

- `buz-backend/src/routes/owner.js`
  - owner-only route protection
  - bus registration
  - driver registration
  - driver assignment
  - owner bus/driver listing

- `buz-backend/src/routes/trips.js`
  - start trip session
  - end trip session
  - active buses
  - HTTP location update fallback
  - geofence check
  - boarding confirmation
  - onboard verification

- `buz-backend/src/routes/driver.js`
  - bus-device login
  - assigned drivers
  - driver PIN verification
  - active trip booking/check-in support

- `buz-backend/prisma/schema.prisma`
  - core models: `User`, `Bus`, `Driver`, `BusDevice`, `TripSession`, `BoardingSession`, `SeatBooking`

- `buz-app/lib/constants.dart`
  - API and socket URL configuration
  - emulator/local network fallback handling

- `buz-app/lib/services/backend_client.dart`
  - Flutter HTTP retry/fallback client

## Important Backend Structure

Server entry:

- `server.js` creates Express app and HTTP server.
- Socket.IO is attached to the same HTTP server.
- `app.set('io', io)` makes Socket.IO available inside REST routes.
- Routes are mounted with clear prefixes:
  - `/api/auth`
  - `/api/admin`
  - `/api/owner`
  - `/api/driver`
  - `/api/trips`
  - `/api/search`
  - `/api/bookings`
  - `/api/safety`
  - `/api/chatbot`
  - `/api/history`

Middleware and security basics:

- `helmet()` adds basic HTTP security headers.
- `cors()` allows Flutter/mobile clients to call the backend during development.
- `express.json({ limit: '10mb' })` allows JSON request bodies, including larger payloads.
- global rate limiting protects the API from excessive requests.
- auth routes also have a stricter auth-specific limiter.

## API Areas You Must Explain

### Authentication APIs

Main file: `buz-backend/src/routes/auth.js`

Important endpoints:

- `POST /api/auth/register`
- `POST /api/auth/login`
- `POST /api/auth/verify-email`
- `POST /api/auth/resend-verification`
- `POST /api/auth/forgot-password`
- `POST /api/auth/reset-password`

Registration flow:

1. Flutter sends name, email, phone, password, and role.
2. Backend validates the request with `express-validator`.
3. Backend checks whether email already exists.
4. Password is hashed using Argon2.
5. User is created in PostgreSQL through Prisma.
6. OTP is generated for email verification.
7. Response tells Flutter that email verification is required.

Login flow:

1. Flutter sends email and password.
2. Backend finds user by email.
3. Password is verified using Argon2.
4. If passenger or bus owner email is not verified, backend blocks login and resends OTP.
5. If valid, backend returns a JWT and sanitized user details.

Good answer:

> Login is handled through a REST API. Flutter sends credentials to `/api/auth/login`. The backend validates the request, loads the user through Prisma, verifies the Argon2 password hash, checks email verification where required, then returns a JWT containing the user ID and role. Flutter uses that role to navigate to the correct dashboard.

### Owner Bus and Driver APIs

Main file: `buz-backend/src/routes/owner.js`

Important endpoints:

- `GET /api/owner/routes`
- `POST /api/owner/register-bus`
- `POST /api/owner/register-driver`
- `POST /api/owner/assign-driver`
- `GET /api/owner/my-buses`
- `GET /api/owner/my-drivers`

Important point:

All owner routes use:

- `verifyToken`
- `requireRole('BUS_OWNER')`

Bus registration flow:

1. Owner logs in and gets JWT.
2. Flutter sends bus details to `/api/owner/register-bus`.
3. Backend validates plate number, bus type, route, and seat booking flag.
4. Backend creates a `Bus` record with status `PENDING`.
5. Admin later approves or rejects the bus.

Driver registration flow:

1. Owner sends driver name, NIC number, document image URLs, license image URLs, and 4-digit PIN.
2. Backend validates required fields.
3. PIN is hashed with Argon2.
4. Driver is created with status `PENDING`.
5. Admin approval is required before use.

Good answer:

> Owner APIs are protected by JWT and role-based middleware. A bus owner cannot directly create approved buses or drivers; the backend stores them as pending records. Admin approval is a separate control step, which protects the system from fake fleet data entering the live tracking flow.

### Trip and Location APIs

Main file: `buz-backend/src/routes/trips.js`

Important endpoints:

- `POST /api/trips/start`
- `POST /api/trips/end`
- `GET /api/trips/active`
- `POST /api/trips/location`
- `POST /api/trips/geofence-check`
- `POST /api/trips/confirm-boarding`
- `POST /api/trips/verify-still-onboard`
- `POST /api/trips/end-boarding`

Trip start flow:

1. Driver/bus device sends `busId` and `driverId`.
2. Backend checks that the driver is assigned to the bus.
3. Backend deactivates stale trip sessions.
4. If a fresh active trip already exists for the bus, backend reuses it.
5. Otherwise backend creates a new `TripSession`.

Important detail:

The backend has `ACTIVE_TRIP_GRACE_MS = 12 hours`. This prevents old trips from staying active forever but allows same-day journeys to remain active during realistic travel/demo time.

## WebSocket Live Tracking Flow

Main file: `buz-backend/src/socket/tracking.js`

Socket events:

- `connection`
- `join-trip`
- `join-admin-alerts`
- `location`
- `heartbeat`
- `end`
- `disconnect`

Full live tracking flow:

1. Driver/bus device starts a trip and receives a `tripSessionId`.
2. Driver/passenger socket connects to the backend Socket.IO server.
3. Passenger app emits `join-trip` with the `tripSessionId`.
4. Backend puts the socket into room `trip-{tripSessionId}`.
5. Driver/bus device emits `location` with `tripSessionId`, latitude, longitude, speed, and timestamp.
6. Backend checks that the `TripSession` exists and is active.
7. Backend updates `currentLatitude`, `currentLongitude`, `currentSpeedKmh`, and `lastLocationAt`.
8. Backend broadcasts `location_update` and `location` to the trip room.
9. Passenger Flutter map receives the event and updates the marker.

Good answer:

> Live tracking is room-based. Each active trip has a Socket.IO room named using the trip session ID. Passengers join only the room for the trip they are tracking. The driver or bus device sends location events. The backend validates the active trip, persists the latest location in `TripSession`, then broadcasts the location payload to that trip room.

If asked why WebSockets:

> REST APIs are good for one-time actions like registration or booking. Live tracking needs continuous low-latency updates, so WebSockets are better because the server can push updates immediately instead of the passenger app repeatedly polling.

## Flutter-to-Backend Communication

Main files:

- `buz-app/lib/constants.dart`
- `buz-app/lib/services/backend_client.dart`

REST communication:

- Flutter uses HTTP requests to the API base URL.
- `BackendClient` tries the last successful backend URL first.
- If that fails, it tries configured fallback URLs.

Socket communication:

- Flutter uses `socket_io_client`.
- Passenger live tracking, driver dashboard, background tracking, and admin alert features connect to the backend Socket.IO server.

Local network point:

> On a real phone, `localhost` means the phone itself, not the laptop. So for real-device testing, the Flutter `.env` should use the laptop's local network IP, such as `http://192.168.x.x:3000`. For Android emulator, the app can use `10.0.2.2` or ADB reverse depending on setup.

## Local Run Checklist

Before viva day:

1. Start PostgreSQL.
2. Confirm backend `.env` has correct `DATABASE_URL`, `JWT_SECRET`, and API keys if needed.
3. From `buz-backend`, run:

```powershell
npm install
npm run check
npm test
npm run dev
```

4. Confirm backend health:

```powershell
Invoke-RestMethod http://localhost:3000/health
```

5. For a clean demo start, from repo root:

```powershell
.\scripts\start-fresh-dev.ps1 -BackendPort 3000
```

6. If launching Flutter too:

```powershell
.\scripts\start-fresh-dev.ps1 -BackendPort 3000 -StartFlutter
```

7. Check your laptop IP:

```powershell
ipconfig
```

8. Update `buz-app/.env` for real-device demo:

```env
API_BASE_URL=http://YOUR_LAPTOP_IP:3000
SOCKET_URL=http://YOUR_LAPTOP_IP:3000
```

9. Make sure phone and laptop are on the same Wi-Fi or hotspot.
10. Allow Node.js through Windows Firewall if the phone cannot connect.

## Current Verification Status

Checked on this repository:

- `npm run check` passed.
- `npm test` passed.
- Backend unit tests: 7 passed.
- Backend integration tests: 6 passed.

Useful proof statement:

> I verified the backend using the project test script. It validates JavaScript syntax, Prisma schema, Prisma runtime access, trip freshness rules, booking rules, authentication OTP flow, booking grouping, search, driver booking data, and active trip reuse.

## Demo Flow You Should Practice

Practice this flow at least 3 times:

1. Start backend.
2. Show `/health`.
3. Open `server.js` and explain route mounting plus Socket.IO.
4. Login as a test user.
5. Show owner bus registration or explain the API.
6. Show driver/bus-device trip start.
7. Show active trip/location update.
8. Open `tracking.js` and explain socket room broadcasting.
9. Show `schema.prisma` and point to `TripSession`.
10. Explain how stale trips are prevented.

## Likely Viva Questions and Answers

### How is the system structured?

The system has a Flutter frontend, a Node.js Express backend, PostgreSQL database with Prisma ORM, and Socket.IO for real-time communication. REST APIs handle normal operations, while Socket.IO handles live bus tracking.

### How does Flutter communicate with the backend?

Flutter sends HTTP requests to Express APIs for normal operations. The base URLs are configured in `.env` and normalized in `constants.dart`. The `BackendClient` tries fallback URLs so the app can work across emulator, web, desktop, and real-device setups.

### How are APIs organized?

APIs are grouped by module. For example, authentication APIs are under `/api/auth`, owner APIs under `/api/owner`, driver APIs under `/api/driver`, trip/location APIs under `/api/trips`, and admin APIs under `/api/admin`. This keeps each domain separated and easier to maintain.

### How does live location reach the backend?

The driver or bus-device client gets GPS coordinates from the device and emits a Socket.IO `location` event with the active `tripSessionId`. The backend validates that the trip is active, updates the latest location in the `TripSession` table, and broadcasts it to passenger clients in the same trip room.

### Why did you use Socket.IO instead of only REST?

Live tracking needs real-time server-pushed updates. REST would require repeated polling from passengers, which is less efficient and less responsive. Socket.IO allows the backend to push location updates immediately to subscribed clients.

### How do you prevent old/fake active buses?

A bus must have a valid active `TripSession`, and the trip must be fresh according to `lastLocationAt` or `startedAt`. The backend calls `deactivateStaleTrips()` and filters active trips using `freshActiveTripWhere()`. Bus/driver approval and assignment checks also prevent unapproved or unrelated drivers from starting valid trips.

### How did you integrate modules?

I used stable backend contracts. Flutter screens call REST endpoints for actions such as login, registration, bus registration, and trip start. The map/tracking screens use Socket.IO events. Prisma models create the shared database structure used by booking, safety, admin, and tracking modules.

### What happens when a trip ends?

The trip is marked inactive by setting `isActive` to false and `endedAt` to the current time. The backend emits `journey_ended` to the trip room so passenger clients can stop tracking or update their UI.

### What happens if socket disconnects?

Socket.IO handles disconnect events and clients have reconnection logic on the Flutter side. When the client reconnects, it emits `join-trip` again to rejoin the correct trip room.

### What did you personally contribute?

I contributed to the Node.js backend structure, API integration, authentication and registration backend flow, bus and driver registration APIs, WebSocket proof of concept and tracking server, location ingestion, module integration, debugging, and technical architecture/API/database documentation.

## Files to Mention With Confidence

- `buz-backend/server.js`: app/server setup, middleware, routes, Socket.IO.
- `buz-backend/src/socket/tracking.js`: live tracking events and broadcasting.
- `buz-backend/src/routes/auth.js`: registration/login/OTP.
- `buz-backend/src/routes/owner.js`: bus and driver registration.
- `buz-backend/src/routes/trips.js`: trip lifecycle and location API.
- `buz-backend/src/utils/tripFreshness.js`: stale active trip protection.
- `buz-backend/prisma/schema.prisma`: database structure.
- `buz-app/lib/constants.dart`: base URL and socket URL handling.
- `buz-app/lib/services/backend_client.dart`: backend fallback client.

## Weak Points to Prepare

If asked about security:

> My main area was backend/integration, but the backend supports security through JWT middleware, role-based route protection, Argon2 hashing, OTP verification, validation middleware, Helmet, and rate limiting. Ometh owns the deeper security explanation, but I can explain how those controls are wired into the backend.

If asked about database details:

> Thejaka owns the full database/business logic explanation, but from the backend side I worked with key models such as `User`, `Bus`, `Driver`, `BusDevice`, `TripSession`, and `BoardingSession`, because those are needed for registration, tracking, and integration.

If asked about frontend UI:

> Yenuli owns the frontend UI flow, but from the integration side I can explain how Flutter calls APIs through configured base URLs and listens to Socket.IO events for live tracking.

## Final Day Checklist

Bring:

- laptop charger
- phone/emulator ready
- database running
- backend `.env`
- Flutter `.env`
- test credentials
- GitHub/source code accessible
- final report/deliverables
- screenshots or demo data
- this prep file open

Before leaving for viva:

- run `npm test`
- run backend
- check `/health`
- open app
- login with test user
- confirm one backend API works
- confirm socket/live tracking demo path works or know the fallback explanation

