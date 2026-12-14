# Condition Survey visual AI

Android automatically queues condition photographs when captured and, after authorization, submits them sequentially to a private HTTPS vision service. High-confidence results are grouped by area (including identified hold number); ambiguous classifications are held for inspector review. Original photographs stay on the device. Categorized copies are created in the app's private documents folder. No AI output constitutes structural certification.

## Deploy the service

Requires Node.js 22+ and a funded OpenAI API project with access to a current vision-capable model. Deploy behind HTTPS with request-size limits (10 MB JSON), authentication and rate limiting. Set these environment variables privately:

- OPENAI_API_KEY: server-side API key, never embed in Android or source control.
- SURVEY_ACCESS_TOKEN: a unique random token of at least 24 characters.
- OPENAI_MODEL: defaults to gpt-5.4-mini; use a compatible current model with image and structured-output support.
- PORT: defaults to 8080.

Run `node vision-server/server.mjs` from repository root. Check `GET /health`. In the Android app choose Condition Survey, Enable visual AI, enter your HTTPS base URL and private server access token, then authorize processing. Do not send customer photographs without the relevant authorization. The token must be reentered when the process restarts. The service does not store images locally; upstream provider terms and retention apply. A network or analysis failure leaves the photo pending. Apply deployment-level quotas and monitor costs before opening access to other users.

## Current limitations

This is an initial implementation, not a validated survey product. Exact Delta and Marine Surveyor Services Word templates are not embedded in this public repository; generic PDF drafts are supported in two report structures. Word template import/export, multi-survey storage, offline AI and field validation are not implemented. Inspect every finding before issuing a report. A close-up may not identify its cargo hold; no number should be invented.
