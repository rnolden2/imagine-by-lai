# Imagine by Lai

I created this personal project for my daughter to help her complete her daily 10-minute reading goal for school. I wanted her to use her imagination to create stories she would love to read and see herself in those stories. The app now includes personalized storybooks, math practice, and spelling practice.

## Features

### Storybooks and reading

- Generate illustrated stories from a child's idea, with a positive life lesson.
- Personalize stories with a child's name, grade, character description, and preferred themes. Profiles support TK through 8th grade and target reading times of 3, 5, 8, or 10 minutes.
- Read stories with large text and a reading guide. Click words for phonetic spelling and a simple definition, with spoken assistance.
- Generate cover illustrations and store them in Google Cloud Storage. Stories can still be saved when image generation fails, with image recovery available in settings.

### Math and spelling

- Practice addition, subtraction, multiplication, division, fractions, telling time, and number recognition.
- Configure math modes and difficulty for each child, including number ranges, fraction denominators, and clock intervals.
- Practice spelling with spoken prompts, built-in grade-based word lists, and custom words.
- Record practice attempts and view session summaries in the parent dashboard.

### SLT · System Level Thinking

Open SLT at `/slt` or on the Flutter home screen. Choose TK, K, or grades 1–5.
Each grade has three rounds of five original multiple-choice questions. Children can listen
using their device’s speech engine, answer once, then read or hear the explanation.
Scores last for the round and do not enter a child’s practice history.

- TK and K use two choices to explore parts, connections, and changes in familiar objects.
- Grades 1 and 2 introduce shared resources, chains of events, and changes that take time.
- Grades 3–5 explore feedback, bottlenecks, trade-offs, and ways to test a change.

The teaching approach draws on Linda Booth Sweeney’s [When a Butterfly Sneezes](https://asknature.org/resource/when-a-butterfly-sneezes/)
for everyday stories, Donella Meadows’s [Thinking in Systems](https://donellameadows.org/systems-thinking-book-sale/)
for how quantities build up and change, and Peter Senge’s [The Fifth Discipline](https://www.penguinrandomhouse.com/books/163984/the-fifth-discipline-by-peter-m-senge/)
for recurring patterns and feedback. The grade assignments are editorial choices.

Edit `src/lib/slt.json` for both apps. Flutter bundles it via `flutter_app/assets/slt.json`,
a symbolic link to the shared bank.

### Parent dashboard

Open `/` to practice math and spelling, play Space Math, or explore science as a guest.
Choose Settings to unlock the parent dashboard with the configured admin password.
Child profiles, personal stories, Word Kitchen, and saved progress require a parent session or an
authorized device. In Game settings, unlock only the children who use that device;
locking parent settings preserves the device's child access. The science catalog
contains no personal learning data and remains public.

- Create and manage child profiles and story preferences.
- Configure each child's math practice and manage spelling lists.
- Review practice results and clear practice history.
- Manage stories, regenerate illustrations, assign unused images to stories, and create stories from existing images.
- Delete stories while keeping their images in Cloud Storage for later recovery.

## Architecture

| Component         | Implementation                                                              |
| ----------------- | --------------------------------------------------------------------------- |
| App               | Svelte 5, SvelteKit 2, TypeScript, and Vite 8                               |
| Styling           | Tailwind CSS 4                                                              |
| Server            | SvelteKit server routes and actions, built with `@sveltejs/adapter-node`    |
| Database          | Firestore Native, database `hazel` in `api-project-371618`                  |
| Story text        | OpenAI `gpt-6-luna`; Gemini available through the provider setting          |
| Illustrations     | OpenAI `gpt-image-2.6-flare`; Gemini available through the provider setting |
| Word explanations | OpenAI `gpt-6-luna` with structured JSON; Gemini also supported             |
| Speech            | Google Cloud Text-to-Speech, with browser speech synthesis as fallback      |
| Image storage     | Google Cloud Storage with signed read URLs                                  |
| Credentials       | Server environment variables or Google Secret Manager                       |
| Parent login      | Admin password with a signed, expiring HTTP-only session cookie             |

The model names above reflect the configuration in [ai.ts](src/lib/server/ai.ts).
The server uses Application Default Credentials for Firestore and Cloud Storage.
All application collections live below `imagine_by_lai/v1` in the named database.
The database starts fresh. Create profiles in Settings and use the image library
to recover stories. Edit the suggested prompt or enter a new one before generating.
The original image stays in Cloud Storage. The previous story text cannot be
reconstructed exactly from a picture.

## Local setup

Use Node 22.19 or later on the Node 22 line. For local testing, run the Firestore
emulator on port 8798 and export `FIRESTORE_EMULATOR_HOST=127.0.0.1:8798`.
The server selects the demo project when that variable is present. Without it,
development and seed commands target the real named database.

### Install and configure

```sh
npm ci
cp .env.example .env
```

Edit `.env` with your own values:

| Variable          | Purpose                                                                                                                      |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `ADMIN_PASSWORD`  | Parent dashboard password (minimum 4 characters). Use a long, random value. Changing it invalidates existing admin sessions. |
| `OPENAI_API_KEY`  | Optional direct override for the OpenAI key; leave unset to use Secret Manager.                                              |
| `GEMINI_API_KEY`  | Optional direct override used when `AI_PROVIDER=gemini`.                                                                     |
| `GCS_PROJECT_ID`  | Google Cloud project used for Secret Manager lookups.                                                                        |
| `GCS_BUCKET_NAME` | Bucket for story illustrations.                                                                                              |

Direct API keys take precedence over Secret Manager. To use Secret Manager for a value, omit its direct environment variable instead of leaving the example placeholder. Secret names can be overridden with:

| Variable                     | Default secret name |
| ---------------------------- | ------------------- |
| `OPENAI_API_KEY_SECRET_NAME` | `openAI_api_key`    |
| `GEMINI_API_KEY_SECRET_NAME` | `gemini_api`        |

`ADMIN_PASSWORD` is read directly from the runtime environment. Secret names are case-sensitive; the default OpenAI secret is `openAI_api_key`, matching the existing Cloud Run configuration. A deployment can inject that secret into `OPENAI_API_KEY`, or the server can retrieve it through Secret Manager. No local API key is required when Secret Manager access is configured.

Google Cloud clients use Application Default Credentials. For local development with the Google Cloud CLI installed:

```sh
gcloud auth application-default login
```

The credential identity must have access to the configured services and bucket, including the ability to sign image URLs. API keys alone do not configure Cloud Storage or Cloud Text-to-Speech access.

### AI provider selection

`AI_PROVIDER=openai` is the default for story text, cover generation/regeneration, stories created from images, and word explanations. If an OpenAI request fails, the app makes one Gemini fallback attempt. This covers story text and illustrations, word definitions, and kitchen recipe plans and artwork. Explicit model safety refusals are not retried through another provider. Set `AI_PROVIDER=gemini` to use Gemini directly; restart the server or deploy a new revision after changing configuration.

| Variable             | Default               | Purpose                                                                       |
| -------------------- | --------------------- | ----------------------------------------------------------------------------- |
| `AI_PROVIDER`        | `openai`              | Select `openai` or `gemini` for text and images.                              |
| `OPENAI_TEXT_MODEL`  | `gpt-6-luna`          | OpenAI Responses API model for stories, image understanding, and definitions. |
| `OPENAI_IMAGE_MODEL` | `gpt-image-2.6-flare` | GPT Image model for 1024×1024 PNG illustrations at medium quality.            |

Gemini mode uses `gemini-2.5-flash-lite` for text/definitions and `gemini-3.1-flash-lite-image`
for illustrations. With OpenAI selected, a failed request can use the single Gemini
fallback described above. OpenAI requests use bounded timeouts and no automatic
SDK retries. Image failures retain the existing story-recovery behavior.

The OpenAI SDK and Secret Manager key integration are shared across these operations. See the [OpenAI image generation guide](https://developers.openai.com/api/docs/guides/image-generation) for API requirements. Google Cloud Storage and Cloud Text-to-Speech remain in use. Word Kitchen reserves a separate allowance before each Gemini fallback and records the actual image provider in asset provenance. If both providers fail, the job stops with `AI_PROVIDERS_FAILED`. Provider attempts share an overall timeout: OpenAI gets half, and Gemini gets the remaining time. A timed-out primary request may still be billed.

### Run

```sh
npm run dev -- --open
```

Vite normally serves the app at `http://localhost:5173`. Use `/login` to unlock the parent dashboard and create child profiles. Math and spelling are available at `/math` and `/spelling`.

To build and preview locally:

```sh
npm run build
npm run preview
```

The production Node entry point is `build/index.js`. With Node 22, you can explicitly load local environment values when running it:

```sh
node --env-file=.env build/index.js
```

## Tests and checks

Install Chromium for browser-based unit and end-to-end tests:

```sh
npx playwright install chromium
```

| Command                                       | Purpose                                                           |
| --------------------------------------------- | ----------------------------------------------------------------- |
| `npm run lint`                                | Check formatting and run ESLint.                                  |
| `npm run test:unit -- --run`                  | Run Vitest server and browser tests once.                         |
| `npm run test:unit -- --run --project=server` | Run only Node-based unit tests.                                   |
| `npm run test:e2e`                            | Build and preview the app, then run the default Playwright suite. |
| `npm run test:e2e:math`                       | Run the isolated math-settings regression suite.                  |
| `npm test`                                    | Run unit tests followed by the default end-to-end suite.          |

The named end-to-end suites use isolated fixture backends and test credentials;
none access live Firestore. They verify production builds but do not establish a
deployed database's schema, IAM, or service permissions. See the
[math regression test guide](e2e/README.md) for details and the installed-Chrome
option.

## Deployment

The [Dockerfile](Dockerfile) builds with the npm lockfile on the same pinned Node
22 patch release used by deployment verification, prunes development dependencies,
runs as the unprivileged `node` user, and starts `build/index.js` on port 3000. The
hosted readiness workflow also runs the image with a read-only filesystem, dropped
Linux capabilities, bounded resources, and a `/health/live` smoke check.

The workspace also includes Cloud Run deployment configuration. See the [deployment guide](deploy/README.md) for required secrets, runtime permissions, configuration validation, and Skaffold commands. Review its project, service, bucket, and region values for your own environment before deploying.

`docker compose up --build` is a local-only production-image smoke path. It binds
to loopback, loads runtime configuration from the local `.env` file, and runs with
a read-only filesystem, dropped capabilities, and no obsolete SQLite mounts. Do
not use Compose for deployment. The supported release path is the gated Cloud
Build direct production deployment described in the deployment guide.

## Science Constellation

The parent-facing `/science` page connects 148 starter activities for ages 5–10 in a subject-colored constellation. Filter by age, setting, time, supervision, and materials; select an activity to read its instructions and explore related science. See the [science catalog guide](science/README.md) for the resumable AI expansion script targeting 1,000 activities, human review workflow, and optional Firestore import.

```sh
npm run science:catalog -- expand --target 1000
npm run test:science
```

The expansion command previews its plan; add `--run` with `OPENAI_API_KEY` configured to generate drafts. The bundled catalog works without a database import.

## Word Kitchen

Word Kitchen adds a recipe library under `/games`, with Fruit Salad, Pancakes,
and Pizza at three play lengths. Children practice current grade/custom spelling
words while selecting ingredients, measuring, mixing, spelling, and decorating.
Published recipes are shared with every chef. Recipe grade bands are shown as
guidance, while each child's food preferences and practice words still apply.
Cooking steps animate the matching action, including slicing, whisking, pouring,
and sprinkling, with keyboard controls and reduced-motion support.
Progress, assistance, and one completion reward are saved transactionally; a lost
response can be retried without duplicate points. Twenty starter assets are bundled.

Parents manage food preferences, device access, favorite foods, generation jobs,
recipe previews/approval, immutable revisions, and learning evidence at
`/settings/games`. New AI content is generated by an authenticated Cloud Tasks
worker and stays private until the parent approves its exact revision for the shared library. OpenAI is
the default provider; Gemini remains selectable with `AI_PROVIDER=gemini`.

Run `npm run kitchen:seed` to install the three curated recipes. The installer
uses existing WebP files, verifies checksums in Cloud Storage and only adds
missing Firestore records. It uses bundled assets in the emulator. See the
[operations guide](docs/word-kitchen-operations.md).
