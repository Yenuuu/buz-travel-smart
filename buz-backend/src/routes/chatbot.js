const express = require('express');
const { PrismaClient } = require('../../generated/prisma');
const OpenAI = require('openai');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();
const prisma = new PrismaClient();
const openai = new OpenAI({
  apiKey: process.env.OPENAI_API_KEY,
});

// Require authentication for chatbot
router.use(verifyToken);

router.post('/message', async (req, res) => {
  const { message, language } = req.body;
  
  if (!message) {
    return res.status(400).json({ error: 'Message is required' });
  }

  try {
    // 1. Fetch Context from DB
    const [routes, stops, fares, activeTrips] = await Promise.all([
      prisma.route.findMany({ select: { routeNumber: true, name: true } }),
      prisma.stop.findMany({ select: { id: true, name: true, routeId: true, sequence: true } }),
      prisma.fare.findMany({ 
        include: { 
          fromStop: { select: { name: true } }, 
          toStop: { select: { name: true } } 
        } 
      }),
      prisma.tripSession.findMany({ 
        where: { isActive: true },
        include: { 
          bus: { select: { plateNumber: true, type: true } },
          driver: { select: { name: true } }
        }
      })
    ]);

    // 2. Format context for System Prompt
    const context = {
      availableRoutes: routes.map(r => `${r.routeNumber}: ${r.name}`),
      stops: stops.map(s => `${s.name} (Route ID: ${s.routeId})`),
      fares: fares.map(f => `${f.fromStop.name} to ${f.toStop.name}: Base Price LKR ${f.basePrice}, AC Surcharge LKR ${f.acSurcharge}`),
      liveBuses: activeTrips.map(t => `Bus ${t.bus.plateNumber} (${t.bus.type}) on Route ${t.busId}. Current Loc: ${t.currentLatitude}, ${t.currentLongitude}`)
    };

    const systemPrompt = `You are BuZ Assistant, a bus travel helper for Sri Lanka.
You ONLY answer questions about:
1. Fastest bus route between two stops (use active trip data for live ETAs)
2. Cheapest bus route (compare fares from fare table below)
3. Bus route numbers, stop names, fare prices
4. Next bus arrival times based on active trips

Context Data:
- Routes: ${JSON.stringify(context.availableRoutes)}
- Stops: ${JSON.stringify(context.stops)}
- Fares: ${JSON.stringify(context.fares)}
- Live Buses: ${JSON.stringify(context.liveBuses)}

If asked ANYTHING outside Sri Lanka bus travel, politely say:
'I can only help with bus travel in Sri Lanka! Try asking about routes, fares, or bus timing.'

Please respond in the following language: ${language || 'English'}.
Keep responses helpful, concise, and professional.`;

    // 3. Call OpenAI
    const completion = await openai.chat.completions.create({
      model: "gpt-3.5-turbo",
      messages: [
        { role: "system", content: systemPrompt },
        { role: "user", content: message }
      ],
      max_tokens: 300,
    });

    const reply = completion.choices[0].message.content;
    res.json({ reply });

  } catch (err) {
    console.error('[Chatbot Error]', err);
    res.status(500).json({ error: 'Failed to get response from assistant' });
  }
});

module.exports = router;
