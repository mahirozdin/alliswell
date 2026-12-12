import {
  APP_STORE_URL,
  APP_URL,
  DOCS_URL,
  LINUX_DOWNLOAD_URL,
  MCP_GUIDE_URL,
  MCP_URL,
  PLAY_URL,
  VERSION,
  WINDOWS_DOWNLOAD_URL,
} from '../site.js';

export default {
  hero: {
    eyebrow: `v${VERSION} · source available · free for personal use`,
    desktopAlt:
      'AllisWell on the web: Home with overdue and today groups, project badges, tag chips, a quick-access rail and a month calendar',
    phoneAlt: 'AllisWell on iPhone: the same day, with the month calendar and the overdue group',
    words: {
      stars: 'stars',
      github: 'Source on GitHub',
      availableOn: 'Available on',
    },
  },

  pillars: [
    {
      key: 'own',
      icon: '🔐',
      title: 'It is genuinely yours',
      body: 'Run AllisWell on your own server with your own MySQL database and domain. Free for personal use.',
    },
    {
      key: 'alarm',
      icon: '⏰',
      title: 'Alarms, not notifications',
      body: 'Urgent reminders ring through Silent mode and Focus, keep re-alerting until you acknowledge them, and write a log entry explaining themselves when the OS gets in the way.',
    },
    {
      key: 'sync',
      icon: '📅',
      title: 'Google Calendar sync in both directions',
      body: 'Your tasks become Google events, your edits in Google come back, and your existing events show up next to today’s work. On iPhone and Mac, tasks are mirrored into Apple Calendar too — one way, for now.',
    },
    {
      key: 'ai',
      icon: '🤖',
      title: 'AI on your terms — or none at all',
      body: 'Add AllisWell to the Claude or ChatGPT subscription you already pay for, or bring your own key (even a local Ollama). Every suggestion waits for your tap.',
    },
  ],

  features: [
    {
      id: 'home',
      eyebrow: 'The day',
      title: 'One surface for everything that is due',
      body: 'Overdue, today, this week and the next 30 days in one chronological scroll, with a month calendar beside it. Flip the same day into a kanban Board with columns you name, hide and reorder.',
      points: [
        'Dateless captures pinned on top — nothing gets lost because it had no date',
        'Drag between columns, or use the visible status button when dragging is awkward',
        'A finished task stays on today’s list, struck through, until midnight',
      ],
      shot: 'web/home-light.jpg',
      shotDark: 'web/home-dark.jpg',
      alt: 'AllisWell Home on the web: overdue and today groups, project badges, tag chips and a month calendar',
    },
    {
      id: 'board',
      eyebrow: 'Board',
      title: 'The same tasks, as a kanban',
      body: 'Open, In progress, Waiting, Completed — or whatever set of statuses your work actually has. Columns are yours to hide and reorder, and every card keeps its project, tags, priority and repeat badge.',
      points: [
        'Your column layout is remembered per device',
        'Hidden statuses stay reachable as move targets',
        'Not a separate list: it is the same data, rearranged',
      ],
      shot: 'web/board.jpg',
      alt: 'AllisWell Board view with Open, In progress, Waiting and Completed columns',
    },
    {
      id: 'alarms',
      eyebrow: 'Reminders',
      title: 'A reminder that gets you out of the meeting',
      body: 'Ordinary reminders arrive at the exact minute. Urgent ones ring like an alarm — through Silent mode, through Focus — and keep coming back on a chain until you acknowledge them.',
      points: [
        'Snooze presets that tell you exactly when they will ring again',
        'Silence one task’s alarms without completing it',
        'Your own ringtone, or one you upload',
        'A privacy mode that hides the task’s text on the lock screen',
      ],
      shot: 'web/reminders.jpg',
      alt: 'AllisWell reminder settings: alarm profile, re-alert chain, sound library',
    },
    {
      id: 'recurrence',
      eyebrow: 'Repeats',
      title: 'Ask for the 31st and February answers',
      body: 'Every day, every weekday, the last day of the month, the 2nd Tuesday, the first Monday after the 22nd. Pick a day that a month does not have and AllisWell clamps to the nearest real one — Google Calendar drops the month entirely.',
      points: [
        'A live “next 5” preview shows the days before you commit',
        'Occurrences are real tasks — they appear in search, the calendar and the widget',
        'Editing one asks how far it reaches: this, this and future, or all',
        'Or repeat N days, weeks or months after you complete it — the water filter, 90 days after the last change',
      ],
      shot: 'web/home-dark.jpg',
      alt: 'A repeating task in AllisWell, with its repeat badge on the list row',
    },
    {
      id: 'notes',
      eyebrow: 'Notes & files',
      title: 'The document half of the job',
      body: 'Markdown notes with live syntax while you type and a real GFM reading view — tables, task lists, KaTeX, Mermaid. Inline images, linked to tasks and projects, exportable as .md or PDF. Attach any file to anything, and browse the lot in a Files section with nestable folders.',
      points: [
        'A project’s README note becomes its overview page',
        'Attachments go straight to Cloudflare R2 or any S3 — bytes never pass through the API',
        'Pin, archive, card grid or list',
      ],
      shot: 'web/notes.jpg',
      alt: 'AllisWell Notes: pinned notes, project links, README filter',
    },
    {
      id: 'markdown',
      eyebrow: 'Notes',
      title: 'A markdown workspace, not a text box',
      body: 'Notes render GitHub-flavoured markdown properly — tables with their alignment, task lists, callouts, real mathematics, syntax-coloured code, and Mermaid diagrams drawn as diagrams. One document, two ways to look at it: Reading, and the markdown source with live syntax as you type.',
      points: [
        'Open a .md file from your own computer, edit it, and save it back to that file',
        'The file is never written behind your back — and if something else changed it, you choose what happens',
        'Outline, folding, find and replace, a command palette, and slash commands everywhere',
      ],
      ratio: '1440 / 900',
      shot: 'web/project-readme.jpg',
      alt: 'A project’s README in AllisWell, with its markdown rendered as a document — headings, a table, a task list and a quote',
    },
    {
      id: 'files',
      eyebrow: 'Files',
      title: 'Folders, and everything attached anywhere',
      body: 'A workspace-wide file manager with nestable folders, plus a Files tab inside every project and an Attachments section on every task.',
      points: [
        'Presigned uploads — your storage, your bucket, your bill',
        'Sources view shows where each file is attached',
        'Works with MinIO locally and R2 in production',
      ],
      shot: 'web/files.jpg',
      alt: 'AllisWell Files section with folders and uploaded documents',
    },
    {
      id: 'search',
      eyebrow: 'Search',
      title: 'Search that ignores accents',
      body: 'Type “muller” and find Müller. Type “cafe” and find café. Ranked title → tag → body, running over the copy of your data on the device, so it answers instantly and works with the network off.',
      points: [
        'Case- and diacritic-insensitive across the Latin alphabets — ß, ñ, å, ø, ł, č and the rest',
        'Handles the letters database engines get wrong, so results do not depend on your server’s collation',
        'Offline, because the index is local',
      ],
      shot: 'web/search.jpg',
      alt: 'Searching AllisWell notes for “muller” and finding “Kickoff at Café Müller”',
    },
    {
      id: 'widget',
      eyebrow: 'Home Screen',
      title: 'Your day, without unlocking anything',
      body: 'The widget mirrors the same buckets Home does — overdue, undated, today — under a header carrying the date, the system clock and how many tasks today actually holds. It reads the same data the app does, without unlocking anything.',
      points: [
        'A clock that really ticks — not a number frozen at the last refresh',
        'The count is what is on you today: overdue plus due today, hidden at zero',
        'iPhone and Android, in light and dark, from the same task data',
      ],
      // A phone Home Screen belongs in phone chrome; the default browser frame
      // would draw a fake URL bar around an iPhone.
      frame: 'phone',
      ratio: '1320 / 2868',
      shot: 'ios/12-widget.jpg',
      shotDark: 'ios/13-widget-dark.jpg',
      alt: 'The AllisWell widget on the iPhone Home Screen: the date and the system clock in the header, today’s open count beneath it, then overdue, undated and today’s tasks',
    },
  ],

  recurrence: {
    eyebrow: 'Recurrence',
    title: '“The 31st” should mean month end',
    lede: 'Set a monthly task on the 31st and a calendar that follows RFC 5545 to the letter simply skips every month that has no 31st. Your rent does not skip February.',
    note: 'AllisWell clamps backwards to the last real day — per value, and the result is a set, so a window like 23–29 in a 28-day February collapses instead of emitting the 28th twice.',
    rule: 'Rule: every month on day 31',
    columns: { month: 'Month', them: 'RFC 5545 / Google', us: 'AllisWell' },
    skipped: '— skipped —',
    months: [
      { label: 'December', them: '31 Dec', us: '31 Dec' },
      { label: 'January', them: '31 Jan', us: '31 Jan' },
      { label: 'February', them: null, us: '28 Feb' },
      { label: 'March', them: '31 Mar', us: '31 Mar' },
      { label: 'April', them: null, us: '30 Apr' },
    ],
  },

  mobile: {
    eyebrow: 'One codebase',
    title: 'The same app, everywhere you are',
    lede: 'iPhone, Android, the browser, and native builds for macOS, Windows and Linux — from one Flutter codebase, with a local database on each of them.',
    shots: [
      {
        src: '/shots/ios/01-home.jpg',
        caption: 'Home — iPhone',
        alt: 'AllisWell Home on iPhone with the month calendar and overdue tasks',
      },
      {
        src: '/shots/ios/07-task-detail-repeat.jpg',
        caption: 'A repeating task',
        alt: 'Task detail on iPhone: urgent alarm, repeat rule “every month on day 31”, due 30 September',
      },
      {
        src: '/shots/ios/08-repeat-dialog.jpg',
        caption: 'The next five days',
        alt: 'The Repeat dialog on iPhone showing a live preview of the next five occurrences',
      },
      {
        src: '/shots/android/01-home.jpg',
        caption: 'Home — Android',
        alt: 'AllisWell Home on an Android phone',
      },
      {
        src: '/shots/android/09-alarm-ring.jpg',
        caption: 'An alarm, on Android',
        alt: 'AllisWell’s full-screen urgent reminder on Android, with an Acknowledge button and snooze presets',
      },
      {
        src: '/shots/android/04-projects.jpg',
        caption: 'Projects — Android',
        alt: 'AllisWell Projects on an Android phone',
      },
    ],
  },

  ai: {
    eyebrow: 'AI · entirely optional',
    title: 'Two honest ways to use a model — and zero is one of them',
    lede: 'Capture works with no AI at all. When you do want it, nothing is resold to you and nothing is trained on you.',
    tracks: [
      {
        title: 'Add AllisWell to Claude or ChatGPT',
        body: 'AllisWell is a remote MCP server. Connect it to the subscription you already pay for and ask about your day, from inside the assistant you already use.',
        points: [
          'OAuth 2.1 with PKCE — dynamic registration and client metadata documents, so every Claude option works',
          'Read-first tools; there is no delete tool, and there never will be',
          'Self-hosters get their own connector URL with no directory listing needed',
        ],
        link: { label: 'Connector URL and setup', href: '/#mcp' },
      },
      {
        title: 'Bring your own key',
        body: 'Anthropic, OpenAI, Gemini, OpenRouter — or a local Ollama, where nothing leaves the machine. Chat with your tasks, press and hold to speak one into being, or share any text into the app.',
        points: [
          'Speech is transcribed on the device: your voice never leaves it, only the text does',
          'The model gets no write tools — it proposes, you confirm with one tap',
          'The consent screen states each provider’s real data policy, including the ones that train on you',
        ],
        link: { label: 'How AI works here', href: `${DOCS_URL}/AI.md` },
      },
    ],
    foot: 'Not interested? Leave it off. AllisWell has no AI account, sends nothing anywhere by default, and every capture surface works without a model.',
  },

  mcp: {
    eyebrow: 'MCP connector',
    title: 'Ask Claude or ChatGPT about your day',
    lede: 'AllisWell is a remote MCP server. Paste one URL into the assistant you already pay for, sign in once, and it can read your tasks and notes — and add or finish them with your approval.',
    urlLabel: 'Connector URL for alliswell.space accounts',
    url: MCP_URL,
    selfHost:
      'Self-hosting? Your URL is your API_PUBLIC_URL followed by /mcp — the app shows it, with a copy button, under Settings → Integrations.',
    clients: [
      {
        name: 'Claude',
        note: 'Free, Pro and Max',
        steps: [
          'Settings → Connectors → Add custom connector',
          'Paste the URL above, press Add, then Connect',
          'Sign in with your AllisWell email and password',
        ],
      },
      {
        name: 'Claude Team & Enterprise',
        note: 'An Owner adds it once',
        steps: [
          'Owner: Organization settings → Connectors → Add custom connector, with the URL above',
          'Any OAuth option works; there is no client ID or secret to enter',
          'Each member: Settings → Connectors → Connect, with their own account',
        ],
      },
      {
        name: 'ChatGPT',
        note: 'Plus, Pro and Business',
        steps: [
          'Settings → Apps & Connectors → Advanced settings → Developer mode',
          'Create a connector with the URL above and OAuth',
          'Sign in and approve, exactly as in Claude',
        ],
      },
    ],
    promptsTitle: 'Then just ask',
    prompts: [
      'What is overdue today?',
      'Add “renew passport” to Errands for next Friday, urgent',
      'Summarise my renovation notes and list the open tasks',
    ],
    safety:
      'Every write asks for your approval first, every AI change lands in the action log, and there is no delete tool at all.',
    link: { label: 'Full setup guide & troubleshooting', href: MCP_GUIDE_URL },
    copyLabel: 'Copy',
    copiedLabel: 'Copied',
  },

  api: {
    eyebrow: 'REST API',
    title: 'Everything the app does, your scripts can do',
    lede: 'Mint a personal API key in Settings and the whole surface opens up — tasks, notes, projects, files, reminders. Plain bearer auth, no OAuth dance, no SDK to install. A cron job is three lines.',
    command: `export ALLISWELL_KEY="awk_…"     # Settings -> API access and management

curl -X POST "https://api.alliswell.space/api/v1/workspaces/$WS/tasks" \\
  -H "Authorization: Bearer $ALLISWELL_KEY" \\
  -H 'Content-Type: application/json' \\
  -d '{"title": "Pay the electricity bill", "isUrgent": true}'`,
    points: [
      'Every endpoint documented with its parameters, an example request and an example response — generated from the server’s own schemas, so it cannot drift',
      'A key is bound to one workspace, and can never delete your account, touch your AI provider keys, mint more keys or change your password',
      'Bulk import and export for notes and tasks, plus Todoist and TickTick exports read as they are, so moving in or out is a script rather than a support ticket',
    ],
    link: { label: 'Read the API documentation', href: '/docs/api' },
    secondary: {
      label: 'Postman collection',
      href: '/downloads/alliswell.postman_collection.json',
    },
    terminalTitle: 'your cron job',
    copyLabel: 'Copy',
    copiedLabel: 'Copied',
  },

  switchFrom: {
    eyebrow: 'Moving in',
    title: 'Switch from Todoist or TickTick',
    lede: 'Bring your tasks with you. Export from the app you are leaving, choose the file in Settings › Data › Import, and look at what will come in before anything is written.',
    steps: [
      {
        title: 'Export',
        body: 'Todoist: Settings › Backups, or a project’s Export as CSV. TickTick: Settings › Backup & Import › Generate backup, on the web.',
      },
      {
        title: 'Preview',
        body: 'Tasks, repeating tasks, sub-items, projects and tags are counted, and anything that cannot come over exactly is listed with the row it came from.',
      },
      {
        title: 'Import',
        body: 'Run the same file again later and nothing is duplicated. A task you deleted stays deleted.',
      },
    ],
    mapping: [
      'Projects and lists become projects; labels, sections and board columns become tags',
      'Sub-tasks become checklist items; priorities p1–p4 become high, medium, low and none',
      'Due dates keep their time and time zone; repeats become AllisWell repeats when the rule is exact, and stay in the description when it is not',
      'Imported tasks never ring as urgent alarms; completed tasks are optional',
    ],
    note: 'Apple Reminders has no export file, so there is no importer for it.',
    link: { label: 'The same import as one API call', href: '/docs/api' },
  },

  comparison: {
    eyebrow: 'Honest comparison',
    featureHeading: 'Feature',
  },

  selfHost: {
    eyebrow: 'Self-hosting',
    command: `curl -O https://raw.githubusercontent.com/mahirozdin/alliswell/main/docker-compose.selfhost.yml
curl -o .env https://raw.githubusercontent.com/mahirozdin/alliswell/main/.env.selfhost.example

echo "JWT_ACCESS_SECRET=$(openssl rand -hex 32)"  >> .env
echo "JWT_REFRESH_SECRET=$(openssl rand -hex 32)" >> .env
nano .env            # your domains + database passwords

docker compose -f docker-compose.selfhost.yml up -d`,
    terminalTitle: 'your server',
    copyLabel: 'Copy',
    copiedLabel: 'Copied',
  },

  download: {
    eyebrow: 'Get it',
    title: 'In your browser, on your phone and on your desktop',
    lede: 'The web app is live and complete — sign up and it works on every device you own. The Android app is on Google Play and the iPhone app is on the App Store, both free. Windows and Linux builds are attached to every release; macOS builds from source.',
    web: {
      title: 'Web app',
      status: 'Live now',
      body: 'The full app at alliswell.space/app — offline-capable, installable, nothing to download.',
      cta: { label: 'Open alliswell.space/app', href: APP_URL },
    },
    stores: [
      {
        name: 'Google Play',
        status: 'Live now',
        body: 'The Android app, on the store — alarm-grade reminders, offline-first sync and the home-screen widget included.',
        icon: 'android',
        cta: { label: 'Get it on Google Play', href: PLAY_URL },
      },
      {
        name: 'App Store',
        status: 'Live now',
        body: 'The iPhone app, on the store — the same alarm-grade reminders, offline-first sync and Home Screen widget.',
        icon: 'apple',
        cta: { label: 'Download on the App Store', href: APP_STORE_URL },
      },
      {
        name: 'Windows',
        status: 'Download',
        body: 'Windows 10 and 11, 64-bit: unzip and run alliswell.exe. Not code-signed yet, so SmartScreen asks once: More info › Run anyway.',
        icon: 'windows',
        cta: {
          label: 'Download for Windows (.zip)',
          href: WINDOWS_DOWNLOAD_URL,
        },
      },
      {
        name: 'Linux',
        status: 'Download',
        body: '64-bit: extract and run ./alliswell. Needs GTK 3, libsecret and GStreamer, which most desktops already have.',
        icon: 'linux',
        cta: {
          label: 'Download for Linux (.tar.gz)',
          href: LINUX_DOWNLOAD_URL,
        },
      },
    ],
    selfHostNote: 'You can also run the same app on your own server.',
    comingSoon: 'Coming soon',
  },

  footer: {
    blurb:
      'Source-available, self-hosted tasks, notes and alarm-grade reminders. Free for personal use. Built in the open, one task at a time.',
    privacyLabel: 'Privacy',
    supportLabel: 'Support',
    starsWord: 'stars',
    forksWord: 'forks',
  },
};
