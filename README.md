# 🚌 BuZ – Travel Smart

**BuZ** is a state-of-the-art public transport management and journey-hacking ecosystem designed for Sri Lanka. It combines a high-fidelity Flutter mobile application with a powerful Node.js/Prisma backend to provide real-time bus tracking, automated booking, and AI-powered passenger support.

---

## 🚀 Key Features

### 👤 Passenger Experience
*   **Smart Search**: Find the best bus routes between any two stops with live ETA calculations.
*   **Real-time Tracking**: Visualize bus locations on an interactive Google Map via Socket.io.
*   **Mr. BuZ AI Assistant**: A global, persistent support agent that answers travel questions, provides fare info, and helps with navigation.
*   **Integrated Payments**: Managed digital wallet with support for multiple payment methods.
*   **Journey History**: Complete audit trail of past travels, including routes and timestamps.
*   **Safe Travel (SOS)**: One-tap emergency triggers and direct support calling.
*   **Multi-language**: Full support for English, Sinhala, and Tamil.

### 🤖 Mr. BuZ AI Agent
The built-in assistant uses **Google Gemini** (with OpenAI fallback) to:
*   Identify the cheapest and fastest routes.
*   Explain fare structures and AC surcharges.
*   Provide real-time updates on active buses.
*   Offer smart, rule-based fallbacks if AI services are unavailable.

---

## 🛠 Tech Stack

### Frontend (Mobile App)
*   **Framework**: Flutter (v3.5+)
*   **Maps**: `google_maps_flutter`
*   **State Management**: Provider
*   **Real-time**: `socket_io_client`
*   **Design**: custom design system using `GoogleFonts` (Poppins for headings, Inter for body).
*   **Persistence**: `flutter_secure_storage` & `shared_preferences`.

### Backend (API & Server)
*   **Runtime**: Node.js
*   **Framework**: Express.js
*   **Database**: PostgreSQL
*   **ORM**: Prisma
*   **Auth**: JWT (JSON Web Tokens) with `argon2` hashing.
*   **Security**: `helmet`, `cors`, and `express-rate-limit`.

---

## 📦 Project Structure

```bash
buz-travel-smart/
├── buz-app/          # Flutter Mobile Application
│   ├── lib/
│   │   ├── screens/  # Feature-specific UI (Auth, Passenger, Chatbot)
│   │   ├── services/ # API, Geofencing, and Auth logic
│   │   └── widgets/  # Shared components (AppDrawer, AiAgentFab)
│   └── assets/       # Brand icons and images
└── buz-backend/      # Node.js REST API & WebSocket Server
    ├── prisma/       # Database Schema & Seed scripts
    ├── src/
    │   ├── routes/   # API Endpoints (Auth, AI, Search, Trips)
    │   └── socket/   # Real-time WebSocket handlers
    └── server.js     # Main entry point
```

---

## ⚙️ Setup & Installation

### 1. Backend Configuration
1.  Navigate to `buz-backend/`.
2.  Install dependencies: `npm install`.
3.  Configure `.env` file:
    ```env
    DATABASE_URL="postgresql://user:pass@localhost:5432/buz_db"
    JWT_SECRET="your_secret_key"
    PORT=3000
    OPENAI_API_KEY="sk-..."
    GEMINI_API_KEY="AIza..."
    GOOGLE_MAPS_API_KEY="AIza..."
    ```
4.  Run migrations: `npx prisma migrate dev`.
5.  Start server: `npm run dev`.

### 2. Frontend Configuration
1.  Navigate to `buz-app/`.
2.  Install dependencies: `flutter pub get`.
3.  Configure `.env` in the root of `buz-app/` with your `BASE_URL`.
4.  Run the app: `flutter run`.

---

## 🔑 Test Credentials (Dummy Data)

| Role | Email | Password |
| :--- | :--- | :--- |
| **Passenger** | `passenger@buz.lk` | `pass1234` |
| **Admin** | `admin@buz.lk` | `admin123` |
| **Bus Owner** | `owner@buz.lk` | `owner123` |

---

## 🎨 Design System

*   **Typography**: Poppins (Bold/SemiBold) for headers, Inter for long-form text.
*   **Primary Colors**:
    *   `#0047AB` (Primary Blue)
    *   `#F8FAFC` (Background Surface)
*   **Spacing**: 8-point grid system for consistent layouts.

---

> [!NOTE]
> This project was built by **Group 08** as part of the Enterprise Application Development module.
