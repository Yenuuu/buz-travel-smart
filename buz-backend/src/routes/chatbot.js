const express = require("express");
const prisma = require("../utils/prisma");
const { verifyToken } = require("../middleware/auth");

const router = express.Router();

// ── Optional AI setup (Gemini preferred, OpenAI fallback) ─────────────────────
let aiEnabled = false;
let generateAIReply = null;

if (process.env.GEMINI_API_KEY) {
  try {
    const { GoogleGenerativeAI } = require("@google/generative-ai");
    const genAI = new GoogleGenerativeAI(process.env.GEMINI_API_KEY);
    const model = genAI.getGenerativeModel({ model: "gemini-1.5-flash" });

    generateAIReply = async (prompt) => {
      const result = await model.generateContent(prompt);
      return result.response.text();
    };
    aiEnabled = true;
    console.log("🤖 Chatbot: Gemini AI enabled");
  } catch (e) {
    console.warn(
      "⚠️  Chatbot: Gemini setup failed, using smart fallback:",
      e.message,
    );
  }
} else if (process.env.OPENAI_API_KEY) {
  try {
    const OpenAI = require("openai");
    const openai = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });

    generateAIReply = async (prompt) => {
      const completion = await openai.chat.completions.create({
        model: "gpt-3.5-turbo",
        messages: [{ role: "user", content: prompt }],
        max_tokens: 300,
      });
      return completion.choices[0].message.content;
    };
    aiEnabled = true;
    console.log("🤖 Chatbot: OpenAI enabled");
  } catch (e) {
    console.warn(
      "⚠️  Chatbot: OpenAI setup failed, using smart fallback:",
      e.message,
    );
  }
} else {
  console.log("🤖 Chatbot: No AI key found – running smart rule-based mode");
}

// ── Helper: build DB context ────────────────────────────────────────────────
async function buildContext() {
  const [routes, stops, fares, activeTrips] = await Promise.all([
    prisma.route.findMany({ select: { routeNumber: true, name: true } }),
    prisma.stop.findMany({
      select: { id: true, name: true, routeId: true, sequence: true },
    }),
    prisma.fare.findMany({
      include: {
        fromStop: { select: { name: true } },
        toStop: { select: { name: true } },
      },
    }),
    prisma.tripSession.findMany({
      where: { isActive: true },
      include: {
        bus: {
          select: {
            plateNumber: true,
            type: true,
            route: { select: { routeNumber: true, name: true } },
          },
        },
        driver: { select: { name: true } },
      },
    }),
  ]);
  return { routes, stops, fares, activeTrips };
}

function cleanReply(rawReply) {
  let text = typeof rawReply === "string" ? rawReply : String(rawReply ?? "");
  text = text.trim();

  const fenced = text.match(/^```(?:json|markdown|md)?\s*([\s\S]*?)\s*```$/i);
  if (fenced) text = fenced[1].trim();

  if (
    (text.startsWith("{") && text.endsWith("}")) ||
    (text.startsWith("[") && text.endsWith("]"))
  ) {
    try {
      const parsed = JSON.parse(text);
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        text = String(
          parsed.reply ??
            parsed.message ??
            parsed.answer ??
            parsed.text ??
            text,
        );
      }
    } catch (_) {
      // Keep the original text if it was not valid JSON.
    }
  }

  return text
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/__([^_]+)__/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/^\s*[-*]\s+/gm, "- ")
    .trim();
}

// ── Smart rule-based reply (no AI key required) ─────────────────────────────
function smartReply(message, context) {
  const msg = message.toLowerCase().trim();
  const { routes, stops, fares, activeTrips } = context;

  // ── Greetings ──────────────────────────────────────────────────────────────
  if (/^(hi|hello|hey|good|hola|ayubowan|vanakkam)/i.test(msg)) {
    return `Hello! 👋 I'm **Mr. BuZ**, your smart bus travel assistant for Sri Lanka.\n\nI can help you with:\n• 🚌 Bus routes & schedules\n• 💰 Fares between stops\n• 📍 Live active bus locations\n• 🔍 Finding the best route\n\nWhat can I help you with today?`;
  }

  // ── Active / Live buses ────────────────────────────────────────────────────
  if (/live|active|running|current|now|real.?time/i.test(msg)) {
    if (activeTrips.length === 0) {
      return `🚌 There are no active bus trips at the moment. Please check again shortly or use **Search Buses** from the home screen.`;
    }
    const list = activeTrips
      .slice(0, 5)
      .map(
        (t) =>
          `• **${t.bus.plateNumber}** (${t.bus.type}) - Route ${t.bus.route?.routeNumber ?? "?"}: ${t.bus.route?.name ?? "Unknown"}`,
      )
      .join("\n");
    return `🟢 **${activeTrips.length} active bus(es) right now:**\n\n${list}\n\nUse the **Track** tab to see live locations on the map!`;
  }

  // ── Routes ────────────────────────────────────────────────────────────────
  if (
    /route|bus route|which bus|what bus/i.test(msg) &&
    !/fare|price|cost/i.test(msg)
  ) {
    if (routes.length === 0) {
      return `No routes are configured yet. Please check back later.`;
    }
    const list = routes
      .slice(0, 8)
      .map((r) => `• **${r.routeNumber}** - ${r.name}`)
      .join("\n");
    return `🚌 **Available Routes (${routes.length} total):**\n\n${list}\n\nWant fare info for a specific route? Just ask!`;
  }

  // ── Fare lookup ───────────────────────────────────────────────────────────
  if (/fare|price|cost|how much|ticket|charge/i.test(msg)) {
    // Try to match stop names from the message
    const matchedFares = fares.filter((f) => {
      const from = f.fromStop.name.toLowerCase();
      const to = f.toStop.name.toLowerCase();
      return msg.includes(from) || msg.includes(to);
    });

    if (matchedFares.length > 0) {
      const list = matchedFares
        .slice(0, 5)
        .map(
          (f) =>
            `• **${f.fromStop.name} → ${f.toStop.name}**: LKR ${f.basePrice} (AC: +LKR ${f.acSurcharge})`,
        )
        .join("\n");
      return `💰 **Fare Information:**\n\n${list}\n\nAC buses have an additional surcharge as shown above.`;
    }

    if (fares.length > 0) {
      const sample = fares
        .slice(0, 5)
        .map(
          (f) => `• ${f.fromStop.name} → ${f.toStop.name}: LKR ${f.basePrice}`,
        )
        .join("\n");
      return `💰 **Sample Fares:**\n\n${sample}\n\nTell me your **from** and **to** stop for a specific fare!`;
    }
    return `💰 Fare data isn't available right now. Please use the **Search Buses** feature on the home screen to see live fares.`;
  }

  // ── Stop lookup ─────────────────────────────────────────────────────────
  if (/stop|station|where|location/i.test(msg)) {
    // Try to match a stop name
    const words = msg.split(/\s+/);
    const matched = stops.filter((s) =>
      words.some((w) => w.length > 3 && s.name.toLowerCase().includes(w)),
    );
    if (matched.length > 0) {
      const list = matched
        .slice(0, 6)
        .map((s) => `• **${s.name}**`)
        .join("\n");
      return `📍 **Matching Bus Stops:**\n\n${list}\n\nUse **Search Buses** on the home screen to find buses between these stops!`;
    }
    const sample = stops
      .slice(0, 8)
      .map((s) => `• ${s.name}`)
      .join("\n");
    return `📍 **Some of our Bus Stops:**\n\n${sample}\n\nThere are **${stops.length} stops** in total. Tell me which stop you're looking for!`;
  }

  // ── Next bus / timing ────────────────────────────────────────────────────
  if (/next|when|time|schedule|arrive|depart/i.test(msg)) {
    if (activeTrips.length > 0) {
      const relevant = activeTrips.find((t) => {
        const route = (t.route?.name ?? "").toLowerCase();
        return msg.split(/\s+/).some((w) => w.length > 3 && route.includes(w));
      });
      if (relevant) {
        return `🕐 **Live Bus Found!**\n\n• **${relevant.bus.plateNumber}** is currently active on Route **${relevant.bus.route?.routeNumber}** (${relevant.bus.route?.name}).\n\nUse the **Track** tab to see its real-time location!`;
      }
      return `🕐 There are currently **${activeTrips.length} active buses** running. Check the **Track** tab for live locations.\n\nFor scheduled times, please check with the SLTB or use **Search Buses** to see available services.`;
    }
    return `🕐 No buses are currently active. BuZ shows **real-time** bus locations – please check again when buses are running, or use **Search Buses** to plan your journey.`;
  }

  // ── Off-topic ────────────────────────────────────────────────────────────
  if (
    /weather|food|hotel|hospital|school|cricket|news|sport|movie/i.test(msg)
  ) {
    return `😊 I can only help with **bus travel in Sri Lanka**! Try asking me about:\n• Bus routes\n• Fares\n• Stop locations\n• Active buses`;
  }

  // ── Default ───────────────────────────────────────────────────────────────
  return `🤔 I'm not sure about that. I'm **Mr. BuZ** and I specialize in Sri Lanka bus travel!\n\nTry asking about:\n• **"What buses are running?"**\n• **"Fare from Colombo Fort to Kandy"**\n• **"Show me available routes"**\n• **"Stops near Pettah"**`;
}

// ── Require authentication ────────────────────────────────────────────────────
router.use(verifyToken);

router.post("/message", async (req, res) => {
  const { message, language } = req.body;

  if (!message) {
    return res.status(400).json({ error: "Message is required" });
  }

  try {
    const context = await buildContext();

    // ── If AI is available, use it with the DB context ──────────────────────
    if (aiEnabled && generateAIReply) {
      const contextStr = {
        availableRoutes: context.routes.map(
          (r) => `${r.routeNumber}: ${r.name}`,
        ),
        stops: context.stops.map((s) => s.name),
        fares: context.fares.map(
          (f) =>
            `${f.fromStop.name} to ${f.toStop.name}: LKR ${f.basePrice} (AC +${f.acSurcharge})`,
        ),
        liveBuses: context.activeTrips.map(
          (t) =>
            `Bus ${t.bus.plateNumber} (${t.bus.type}) on Route ${t.bus.route?.routeNumber ?? "?"}: ${t.bus.route?.name ?? ""}`,
        ),
      };

      const systemPrompt = `You are Mr. BuZ, a friendly and helpful bus travel assistant for Sri Lanka.
You ONLY answer questions about Sri Lanka bus travel.

Real-time Data from BuZ system:
- Routes: ${JSON.stringify(contextStr.availableRoutes)}
- Stops: ${JSON.stringify(contextStr.stops)}
- Fares: ${JSON.stringify(contextStr.fares)}
- Live Active Buses: ${JSON.stringify(contextStr.liveBuses)}

If asked ANYTHING outside Sri Lanka bus travel, politely say you can only help with bus travel.
Respond in: ${language || "English"}.
Be concise and friendly.
Return plain text only. Do not return JSON, Markdown, code fences, tables, or bold markers like **.

User question: ${message}`;

      try {
        const reply = await generateAIReply(systemPrompt);
        return res.json({ reply: cleanReply(reply) });
      } catch (aiErr) {
        console.error(
          "[Chatbot] AI error, using smart fallback:",
          aiErr.message,
        );
        // Fall through to smart reply
      }
    }

    // ── Smart rule-based fallback (works without any AI key) ────────────────
    const reply = smartReply(message, context);
    res.json({ reply: cleanReply(reply) });
  } catch (err) {
    console.error("[Chatbot Error]", err);
    res.status(500).json({ error: "Failed to get response from assistant" });
  }
});

module.exports = router;
