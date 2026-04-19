# 🚌 BuZ – Travel Smart

**BuZ** is a state-of-the-art public transport management and journey-hacking ecosystem designed for Sri Lanka. It combines a high-fidelity Flutter mobile application with a powerful Node.js/Prisma backend to provide real-time bus tracking, automated boarding detection, and AI-powered passenger support.

---

## 📐 System Architecture

BuZ operates on a real-time **Client-Server-Socket** architecture, enabling sub-second latency for location streaming and automated geofencing triggers.

```mermaid
graph TD
    subgraph "Passenger Device (Flutter)"
        App[Flutter App UI]
        GMap[Google Maps SDK]
        SocketC[Socket.io Client]
        GF[Geofencing Service]
        Chat[Mr. BuZ UI]
    end

    subgraph "Backend Services (Node.js)"
        Auth[Auth Middleware]
        API[Express REST API]
        SocketS[Socket.io Server]
        RuleEngine[Smart AI Fallback]
    end

    subgraph "Data & External"
        DB[(PostgreSQL / Prisma)]
        GMapsAPI[Google Maps API]
        Gemini[Google Gemini API]
        OpenAI[OpenAI API]
    end

    %% Interactions
    App --> API
    App --> GMap
    SocketC <--> SocketS
    GF --> API
    API <--> DB
    API --> Gemini
    API --> OpenAI
    API --> RuleEngine
    GMap <--> GMapsAPI
```

---

## 🧠 Core Methodology: Geofencing

While the initial proposal explored QR-based activation, the **BuZ MVP** has pivoted to a high-performance **Geofencing Pipeline** for a more seamless user experience:

*   **Boarding Detection**: The app polls user GPS data every **15 seconds** and cross-references it with live bus trajectories on the server via `POST /api/trips/geofence-check`.
*   **Onboard Verification**: Once a journey starts, a background loop verifies the user's presence every **60 seconds** via `POST /api/trips/verify-still-onboard`. 
*   **Fallback Strategy**: QR-scanning infrastructure is maintained as a fallback mechanism for low-GPS accuracy environments.

---

## 📋 Requirement Specifications

### Functional Requirements
| ID | Requirement | Description |
| :--- | :--- | :--- |
| **F01** | **Intelligent Search** | Multi-stop search with live ETA calculations based on traffic and bus data. |
| **F02** | **Live Tracking** | Sub-second visual updates of bus markers on an interactive Google Map. |
| **F03** | **AI Assistant** | "Mr. BuZ" providing contextual support using Gemini/OpenAI/Rule-based engines. |
| **F04** | **Safety Suite** | One-tap SOS triggers and direct emergency calling to transport authorities. |
| **F05** | **Finance Mgmt** | Stateful credit card management and wallet UI for future fare integration. |

### Non-Functional Requirements
| ID | Requirement | Description |
| :--- | :--- | :--- |
| **N01** | **Security** | JWT-based session protection and Argon2id password hashing. |
| **N02** | **Aesthetics** | Premium design system using Poppins (Headings) and Inter (Body) fonts. |
| **N03** | **Availability** | Multi-engine AI fallback ensures 100% service uptime for "Mr. BuZ". |
| **N04** | **Persistence** | Secure local storage for tokens with sensitive data rotation. |

---

## 🎯 Scope Specification

### ✅ In-Scope (Functional MVP)
*   **WebSocket Infrastructure**: Real-time location streaming and socket state management.
*   **Geofencing Monitoring**: Automatic detection of boarding/alighting events.
*   **Passenger Support Ecosystem**: "Mr. BuZ" AI agent and unified Help & Support center.
*   **Authentication & Safety**: Secure user lifecycle and SOS emergency workflows.

### ❌ Out-of-Scope (Future Iterations)
*   **Train Integration**: System remains strictly optimized for Sri Lankan Bus Transport.
*   **Multi-Bus Chaining**: Advanced route chaining across multiple transfers.
*   **Arrival ML Prediction**: Current ETAs use linear trajectory models rather than ML.
*   **Hardware Occupancy**: Bus load detection remains a software-based estimate.

---

## 📦 Project Structure

```bash
buz-travel-smart/
├── buz-app/          # Flutter Mobile Application
│   ├── lib/
│   │   ├── screens/  # Feature-specific UI (Auth, Passenger, Chatbot)
│   │   ├── services/ # API, Geofencing, and Auth logic (15s/60s polling)
│   │   └── widgets/  # Shared components (AppDrawer, AiAgentFab)
│   └── assets/       # Brand icons (Mr. BuZ) and images
└── buz-backend/      # Node.js REST API & WebSocket Server
    ├── src/
    │   ├── routes/   # API Endpoints (Auth, AI, Search, Trips)
    │   └── socket/   # Real-time WebSocket handlers
    └── prisma/       # Database Schema & Migrations
```

---

## 🔑 Test Credentials (Dummy Data)

| Role | Email | Password |
| :--- | :--- | :--- |
| **Passenger** | `passenger@buz.lk` | `pass1234` |
| **Admin** | `admin@buz.lk` | `admin123` |
| **Bus Owner** | `owner@buz.lk` | `owner123` |

---

> [!NOTE]
> This project was built by **Group 08** for the Enterprise Application Development module.
