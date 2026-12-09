# ADR-008 Voice stack

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D5, D10).
- Design id: ADR-8

## Decision

Browser AudioWorklet, one FastAPI WebSocket, Moonshine v2 STT and Kokoro TTS (Piper as the lighter option) on CPU, behind three protocols.

## Context

Push-to-talk now, free, replaceable later.

## Options

- Local Moonshine with Kokoro or Piper
- Deepgram STT with Aura-2 or OpenAI TTS (about $16 to $29 a month, list prices read 2026-11-20)
- Pipecat with ElevenLabs
- LiveKit
- OpenAI Realtime
- Browser Web Speech API

The full speech-to-text, text-to-speech and realtime comparison matrices are in section 17 of the design (`docs/specs/2026-11-20-friday-design.md`), "Comparison" and the two criteria tables that follow it.

## Recommended approach

Local models.

## Reasoning

No key, no cost, audio stays on the PC, and the protocols keep paid vendors one adapter away. OpenAI Realtime bundles its own LLM; LiveKit needs a server; the Web Speech API in Chrome sends audio to Google and is not replaceable. Vendor latency and retention figures are unverified claims.

## Trade-offs

Speed on this PC is unverified (L11 benchmark), voice quality may trail paid vendors, CPU load competes with the rest of the PC.

## When to revisit

The L11 benchmark misses its targets with both Kokoro and Piper, voice quality is unacceptable in daily use, or conversational voice (L21) needs lower latency than local models give. Then add Deepgram behind the same protocols first.
