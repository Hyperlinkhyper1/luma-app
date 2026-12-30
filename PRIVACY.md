# Privacy Policy

**Last updated: December 24, 2026**

luma is a local-first app. This policy explains, plainly, what that means in
practice: what stays on your device, what an optional account sends to the
server, and what a handful of built-in tools talk to on the internet. It
covers the official luma app and the server I operate at
`sync.luma-app.cc`. If you connect the app to a different, self-hosted
server, that server's operator — not me — controls the data sent to it; see
[Self-hosting](#self-hosting) below.

If anything here is unclear, email me — see [Contact](#contact).

## Who is responsible for your data

The controller, meaning the one who decides how and why your data is used,
is the operator of luma. I run luma by myself and have no data protection
officer. You can reach me about anything in this policy at
**luma_inbox@luma-app.cc**.

## The short version

- **Local features work offline.** Luma-server feature requests require an
  approved account, with account-setup exceptions. Update/catalog requests
  and external integrations have separate network behavior.
- **An account is optional**, and needs only an email address and a
  password, or a Google or GitHub sign-in plus a sync passphrase. Your password never reaches the server in readable form.
- **Snapshot contents are encrypted before upload.** The ordinary storage
  endpoint does not receive the decryption key. Metadata remains visible,
  and password guessing or a compromised device can defeat confidentiality.
- **Shared features and AI proxies are separate data flows.** Family
  membership/calendars are readable by the server, and AI proxies handle
  submitted prompts. Do not interpret snapshot encryption as a guarantee
  covering every online feature.
- **The AI Assistant** either talks straight from your device to the AI
  provider you choose using your own API key, or — for the built-in modes
  (Aurora, Nebula, Pulsar) — is relayed through my server to Google,
  OpenRouter or Mistral. My server doesn't store what you asked or what you
  got back, only how much you've used. **The AI service that answers can
  keep your messages under its own terms, and Google may use them to
  improve its products.** Don't put anything in a built-in-mode chat that
  you wouldn't want a third party to read. See [The AI Assistant](#the-ai-assistant).
- **No ads, no analytics SDK, no crash reporter, no data broker.** I don't
  sell your data, and I don't share it except with the services listed in
  this policy, for the feature you're using.

## Data you keep entirely on your device

By default, everything luma stores lives in a local database on your
device: notes, finances, the password vault, calendar entries, your photo
library view, conversations with the AI Assistant, and every other module
and plugin. None of it is sent anywhere unless you explicitly turn on sync
for that specific feature, and even then it's encrypted first (see below).

Some things are never synced, whatever your settings: your local
photo/video library, the private conversations on the Assistant tab, and app
usage/screen-time stats.

## If you create an account

Creating an account is entirely optional and only unlocks sync, family
sharing, and the free-tier AI modes. To create one, I ask for:

- **An email address**, used to identify your account, deliver optional
  verification links, and for account-related notices.
- **A password**, which is never sent to the server as plain text. Your
  device derives a one-way authentication key from it before sending
  anything, and the server stores only a further-hashed version of that key
  — the same technique used for the encryption described below. I cannot
  see, recover, or reset your password.
- **A device label** (e.g. "Windows", "Android"), shown back to you in the
  app so you can tell your devices apart in "Devices signed in."

If you sign in with **Google or GitHub** instead, that service tells my
server your verified email address and an ID for your account there. You then
choose a passphrase that only you know, which does the job of the password
above.

New accounts are approved either by hand or by an email verification link,
depending on how the server is configured; until approved, the app does not
contact the server for anything except that approval step.

## Sync — end-to-end encryption

When you switch a feature's sync on in Settings, your device:

1. Compresses that feature's data.
2. Encrypts it with a key derived from your account password, which never
   leaves your device.
3. Adds an authentication tag so tampering is detectable.
4. Uploads the result.

The ordinary sync endpoint stores that upload as opaque bytes and does not
receive the encryption key. This does not prevent password guessing or a
compromised client from exposing content. Recovery may be possible on a
device retaining the old key; losing all passwords, keys and usable devices
can make data permanently unreadable. See [current limitations](docs/security/SECURITY_ARCHITECTURE.md).

What the server *can* see, because it needs to for the sync protocol to
work at all: your account email, which named feature a given upload
belongs to (e.g. "finance", "passwords"), its size in bytes, a version
number, and the time it was saved — never the content.

Settings sync is enabled for signed-in accounts; other collections are opt-in,
and can turn any of them back off (optionally deleting the server copy) at
any time from Settings.

**Wi-Fi/LAN sync** is a separate, serverless option: your devices exchange
the same encrypted snapshots directly over your local network, and nothing
touches my server at all.

## Family sharing — not end-to-end encrypted

The preceding section describes encrypted snapshots. Family sharing is
different: its whole point is letting
people in your family see what you share with them, so it is **not**
end-to-end encrypted.

If you create or join a family group, the server stores — in plain text,
readable by the server and by other members of the group —
each member's email address and role, pending invite email addresses, and
any calendar events you choose to share with the family (title,
description, location, time, and similar details). Your personal,
non-shared calendar entries stay inside the encrypted sync channel
described above and are never exposed this way.

## The AI Assistant

The Assistant can reach an AI model in three ways. Which one you're using
decides who sees your messages.

### An on-device model

If you download a local model, the whole conversation runs on your own
device. Nothing you type is sent anywhere. The only network traffic is the
one-time model download from Hugging Face.

### Your own API key

The app talks directly from your device to the provider you pick
(Anthropic, OpenAI, Mistral or Google), using a key you enter yourself.
This traffic never passes through my server. Your key is stored on your
device, encrypted at rest, and is sent only to that provider. That
provider's own privacy policy and terms cover what you send it.

### The built-in modes (Aurora, Nebula, Pulsar)

These need an approved account. The app sends your request to my server,
which adds its own provider key and passes the request on to one of these
AI services:

| Service | Run by | Where |
|---|---|---|
| Google AI Studio (Gemini API) | Google | United States |
| OpenRouter | OpenRouter, Inc. | United States. OpenRouter hands the request to the company that runs the chosen model, which can be in the US, the EU, China or elsewhere. |
| Mistral | Mistral AI | France (EU) |

I choose which service and model answers each mode. That can change without
notice, for example when a model is retired or a free quota runs out. The
AI Detector plugin and the "Luma Support" chat use the same relay. Luma
Support always goes to Mistral.

**What the AI service receives:**

- The messages in the conversation you're having, including earlier
  messages in that chat that the app sends along for context.
- The instructions the app adds. These can include your saved Assistant
  memory and the profile notes you wrote in Assistant settings.
- Not your email address, your luma account ID or your IP address. The
  request comes from my server.

**What my server keeps:** not the content of your messages or the replies.
It keeps only usage counts with timestamps, used to enforce your plan's
allowance:

- tokens per mode
- the number of Luma Support messages
- the number of web searches

For each request it also notes the feature, the AI service, the model, the
number of tokens and the cost. Those notes are kept for at most 180 days.
All of this is deleted with your account. The one exception to "no content"
is [scheduled routines](#scheduled-routines).

**What the AI service may keep.** Each service handles your request under
its own terms, not mine:

- **Google:** the built-in modes may run on Google's free (unpaid) tier. On
  that tier, Google keeps prompts and responses, uses them to improve its
  products, and may have human reviewers read them.
- **OpenRouter:** OpenRouter and the model provider it passes your request
  to each apply their own policies. Some providers keep or train on
  prompts, especially for free models.
- **Mistral:** Mistral's API data policy applies.

So treat a built-in-mode chat like any other message sent to an outside
company. **Don't put passwords, health details, financial account numbers
or other people's personal information in it.** If you need a provider's
stricter business terms, use your own API key instead.

**Leaving the EU:** Google and OpenRouter are US companies, and OpenRouter
can pass your request to a provider in another country. Using the built-in
modes therefore sends your messages outside the European Union.

### Scheduled routines

A routine is a question the Assistant answers for you at a set time, also
when your device is off. For that my server has to store it in readable form:
its title, your instructions, its schedule and time zone, and the answers of
its last 10 runs. Each run goes to one of the AI services above. Deleting the
routine or your account deletes all of it.

### Voice typing

When you speak a message, the recording goes to my server to be turned into
text. Either the server does that itself, or it passes the recording on to
OpenRouter and the speech model there. My server doesn't keep the recording
or the text.

### Screen watching

This is off until you switch it on and agree to an explanation that names
the AI service used. While it is on, luma now and then sends a picture of the
window you're using to that service. The picture can show anything in that
window, including other people's messages. luma doesn't save the pictures.

### The classroom

The Text Library's classroom sends the AI service your lesson (country,
school, year, level, subject, book, chapter, paragraph and topic), the
questions already asked and your answers. My server keeps only the country
you picked, until you delete your account. Please don't put your name in an
answer.

### Sorting bank transactions

If you choose "Use the decision model" while importing a bank statement, the
notes of your transactions, whether each is income or an expense, and the
names of your pots go through my server to OpenRouter. Transaction notes can
contain names. I only allow providers there that state they keep nothing and
don't train on it. My server doesn't store it. Without that choice, sorting
happens on your device.

### Web search

When the Assistant searches the web in a built-in mode, it writes a search
query from your conversation. That query goes to a search service
(SearXNG) that I run, which passes it on to public search engines such as
Google, Bing and DuckDuckGo. The engines receive the query text only. They
see it coming from my server, not from your device or IP address. The
search results go back to the AI service answering you, as part of the
conversation.

### Your conversations

Your conversations are stored on your device, whichever way you reach a
model. If you switch chat sync on, they also go through the encrypted sync
described above. The private conversations on the Assistant tab never sync. Your Assistant memory and profile notes sync between your
devices through the encrypted sync described above, like any other
collection.

## Secure Chat (the messaging plugin)

If you install the Chat plugin, it lets you exchange end-to-end encrypted
messages with other luma users. Only your public key is ever uploaded; each
message is sealed on your device such that the server relays it without
being able to read it.

If you're on the receiving end of harassment or illegal content through
Secure Chat, Cloud Files, or Family sharing, report it to
**customerservice@luma-app.cc** — see
[Reporting abuse or illegal content](TERMS.md#reporting-abuse-or-illegal-content)
in the Terms for what happens next.

## Outfits and emotes in Minecraft (the Luma Client)

If you play Minecraft with the Luma Client while signed in to luma, players
who use it see each other's outfits and emotes from the Wardrobe. For that,
the server stores your Minecraft account's ID, what your outfit is made of,
and which luma account it belongs to. Anyone with the client who meets you
in a game sees the outfit, but not your luma account or email.

While other players are near you, the game sends their Minecraft IDs to the
server to ask what they wear. The server answers and does not keep who
asked about whom. When you play an emote, the server passes it on to the
players near you and doesn't store it. To make sure nobody can dress you
but you, the server asks Mojang to confirm your Minecraft name; your
Minecraft sign-in itself is never sent to luma. An outfit that hasn't
changed or been sent again for 60 days is deleted.

You can switch this off in the game under luma's settings, "Share outfits
and emotes with other Luma players". Your outfit is then removed from the
server.

## Published recipes

A recipe, review or photo you publish in the Recipe Book is public: other
luma users can see it, and it is stored in readable form. To report one, email
**customerservice@luma-app.cc**.

## The Team Clipboard and its Discord bot

The Team Clipboard is a shared board for invited moderation teams. The
server stores what members put on it, with their email address.

A team can add luma's bot to its Discord server. **If you write in such a
server, this is what happens to your messages, even if you don't use luma:**

- The bot reads new messages to apply the filters the team set, such as spam
  and swear filters. It keeps recent messages in memory for a short time to
  recognise spam, and doesn't save them.
- If the team switched on the AI check for swearing, a message the filter
  caught is sent to OpenRouter to judge whether it was aimed at someone.
- A post in a forum the team linked is copied to its board: your Discord
  name, the text, replies and attachments. It stays until the team deletes
  it.
- The team sees a list of the bot's last 100 actions, with the Discord names
  involved. It is lost when the server restarts.

Discord handles your messages under its own policy. To have a copied post
removed, ask the team or email me.

## What the server does not do

No crash reporting, no analytics or telemetry SDK, no advertising network,
and no data broker of any kind is built into luma or its server. I don't
sell or rent your personal data. The only third parties that receive it are
the ones this policy names, for the feature you're using. Note that some of
them apply their own terms to it, as [The AI Assistant](#the-ai-assistant)
explains.

Besides your account and sync data, the server records:

- **Anonymous operational data:** host-level metrics (CPU, memory and disk
  of the server itself) and per-plugin download counts. Neither is tied to
  you.
- **Per-account counters:** AI usage counts (see above) and how many
  requests and bytes your account has sent and received, used to spot
  abuse.
- **An activity log** of account events such as registrations, sign-ins
  and password resets, which names the account's email.

All of these are deleted, or scrubbed of your email, when your account is
deleted.

## Why I may use your data

The GDPR requires a legal basis for each use:

| What | Legal basis |
|---|---|
| Your account, sync, family sharing, Secure Chat, published recipes, outfits, Lumina, and the AI features you use | Needed to provide what you asked for (Art. 6(1)(b), contract) |
| The activity log, request counts, rate limits by IP address, and abuse reports | My legitimate interest in keeping the service safe and working (Art. 6(1)(f)) |
| The Discord bot's filters and copied forum posts | The legitimate interest of the team and me in moderating that server (Art. 6(1)(f)) |
| Screen watching, and AI sorting of bank transactions | Your consent (Art. 6(1)(a)), which you can withdraw at any time by switching it off |
| Records the law requires me to keep or hand over | Legal obligation (Art. 6(1)(c)) |

You don't have to give me any data. Without an email address, though, I
can't offer you an account. luma makes no automated decisions about you that
have legal or similarly serious effects.

## Who processes data for me

| Service | What for | Where |
|---|---|---|
| Cloudflare | Carries all traffic between the app and my server, so it sees your IP address | Worldwide, US company |
| Resend | Sends verification codes to your email address | United States |
| An email delivery service | Sends family and chat invites to the address you invite | Email me for the current one |
| Google, OpenRouter, Mistral | The AI features, see [The AI Assistant](#the-ai-assistant) | See there |
| Google, GitHub | Sign-in, only if you choose it | US companies |

**Outside the EU:** Resend states that it is certified under the EU–US Data
Privacy Framework. Cloudflare and Google describe their safeguards in their
own data processing terms. I have no separate data processing agreement with
OpenRouter, so what you send through it may not be protected the way it is
inside the EU. Use an on-device model or your own API key if you don't want
that.

## Third-party services a handful of features talk to

A few optional tools call other services directly from your device, using
only the minimum needed to do their job:

| Feature | Service | What's sent |
|---|---|---|
| App auto-updater | GitHub Releases | An anonymous check for the latest version |
| Plugin marketplace | GitHub (raw content) | An anonymous fetch of the plugin catalog |
| Finance → Stocks | Yahoo Finance / Stooq | The ticker symbol you're looking up — no account or key |
| AI Assistant (your own key) | Your chosen AI provider | Your prompts, using your own API key |
| AI Assistant (on-device model) | Hugging Face | A one-time model download — not your data |
| Wi-Fi Speed Test plugin | Cloudflare | A bandwidth test, like any speed-test site |
| Minecraft Launcher plugin | Microsoft/Xbox login, Mojang, Modrinth, and mod-loader metadata services | Your own Microsoft account sign-in (handled entirely by Microsoft) plus public version/mod metadata lookups |
| Passwords → Breach check (email address) | XposedOrNot, or Have I Been Pwned with your own key | The email address you choose to check |
| Passwords → Breach check (saved passwords) | Have I Been Pwned | The first 5 characters of each password's SHA-1 hash, never the password |
| Passwords → Breach check (inbox) | Your own mail provider | Your sign-in and the words searched for; your mail is read on your device |
| Groceries plugin | groceries.luma-app.cc | Product search terms, to look up prices |
| Recipe Book → Meal chef | The websites of the supermarkets you pick (Jumbo, Albert Heijn, Lidl, Hoogvliet) | An anonymous request for their public recipes and photos, straight from your device — not your answers |
| Converter / launcher tools | GitHub | One-time downloads of tools like ffmpeg — not your data |

None of these send your luma account credentials, your local data, or any
personal information beyond what's listed above.

## Cookies

The app itself doesn't use cookies. The admin dashboard I use to operate
the server sets one strictly-necessary session cookie when I log in to it
— it isn't set for ordinary users of the app or website, and no tracking or
advertising cookies are used anywhere.

## Data retention and deletion

You can delete your account at any time from Settings → Sync & account →
Delete account. Doing so signs out every device and removes from the
server:

- your account record, sign-in links and encrypted sync data
- a family you own, including its members, invites and shared events
- in a family you only belong to: your membership and the events you
  shared
- your Secure Chat key, your chat invites, and every conversation you were
  part of, with its relayed messages
- the recipes you published, with their reviews and photos, and your
  reviews of other people's recipes
- Subway Builder rooms you own, plus your place in anyone else's
- your scheduled Assistant routines, Lumina, and classroom country
- your AI usage and traffic counts
- the outfits your Minecraft accounts wear for other Luma players

Data already stored locally on your own devices, or on the devices of
people you shared with, isn't touched. Deleting your account only affects
the server.

A few records survive in scrubbed form:

- The activity log keeps its entries, but your email is replaced with "a
  deleted account".
- A deletion request you filed keeps its status and date, but loses your
  email and reason.

How long I keep things while you do have an account:

| Data | Kept |
|---|---|
| Account, synced data, families, recipes, Lumina | Until you delete them or your account |
| Sign-in sessions | 90 days after you last used them |
| Notes on each AI request (no content) | At most 180 days |
| Routine answers | The last 10 runs of each routine |
| Minecraft outfits | 60 days after they were last sent |
| Family invites | Valid for 7 days |
| Secure Chat invites | Valid for 14 days |
| Activity log | The latest 2,000 events, after which the oldest drop off |
| IP addresses used for rate limits | In memory only, for a day at most, and never saved to disk |

If you'd like help with a specific case, email me and I'll sort it out by
hand.

You can also ask for deletion from Settings instead of deleting the account
yourself. You don't have to give a reason. I'll only decline if the law
allows or requires me to keep something (for example, an ongoing abuse
report), and I'll tell you why.

Session tokens are stored only as irreversible hashes, never as usable
tokens.

## Children's privacy

luma isn't directed at children, and I don't knowingly collect personal
information from anyone under 13. If you believe a child has created an
account, email me and I'll delete it.

If you're under 16, ask a parent or guardian before you switch on anything
that needs your consent, such as screen watching or AI sorting of bank
transactions.

## Your rights

Wherever you are, you can ask me at any time to:

- Tell you what data I hold about your account.
- Correct inaccurate account data (e.g. your email address).
- Delete your account and its server-side data (or do this yourself in
  Settings).
- Export your data in a common format.
- Limit how I use your data, or stop using it.

You can also **object** to any use based on my legitimate interest, and
**withdraw your consent** at any time. Withdrawing doesn't affect what
happened before. I'll answer within one month.

If you're not happy with how I handle your data, you can complain to the
Dutch data protection authority, the **Autoriteit Persoonsgegevens**
(autoriteitpersoonsgegevens.nl), or to the authority in your own EU country.
I'd appreciate the chance to fix it first.

Since sync data is end-to-end encrypted, I generally can't read it to
answer questions about its *content* — only about account-level metadata
(email, plan, storage used, and similar). Email me at the address below.

## Self-hosting

luma's server is open to self-host — anyone can run their own instance and
point the app at it instead of `sync.luma-app.cc`. If you use a
self-hosted server run by someone else (including yourself), that
operator, not me, controls and is responsible for the data your account
sends to it. This policy only describes the server I personally operate.

## Changes to this policy

If this policy changes in a way that meaningfully affects how your data is
handled, I'll note it here with an updated date, and — for account holders
— call it out in the app.

## Contact

Questions, requests, or reports about privacy: **luma_inbox@luma-app.cc**

To report abuse or illegal content on the service, email
**customerservice@luma-app.cc**.
