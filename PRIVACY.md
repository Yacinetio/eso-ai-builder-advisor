# Privacy

AI Build Advisor works only when you press **Analyze my build**. Nothing is sent automatically.

## What is collected

The addon reads your own character data through the official ESO addon API: name, class, race, level, gear, sets, skill bars, skill lines, champion points, attributes, stats, active buffs and the client language. It does not read chat, mail, guild data, other players or your account name.

## Where it goes

1. The addon writes the snapshot to its SavedVariables file on your PC.
2. The companion app on your PC reads that file and sends it to the **AI provider you chose** (OpenRouter, OpenAI, Anthropic, Gemini, or a local Ollama server).
3. The provider's answer is written back to the addon's `Data/Response.lua`.

The project runs no server and receives none of your data. The provider's own privacy policy applies to what you send them. With Ollama, nothing leaves your PC.

## Credentials

Sign-in and API keys are stored on your PC only, in the companion's config folder with owner-only permissions (an OS keychain is planned). The local sign-in server listens on `localhost` only.

## Telemetry

None. If opt-in telemetry or crash reporting is ever added, it will be off by default and documented here first.
