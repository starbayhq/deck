export const site = {
  name: 'Starbay Deck',
  title: 'Starbay Deck · Your workstation. At your command.',
  description:
    'Open apps with Hatchway, check what’s running with Systems and make Omarchy your own with a Flight Kit. Starbay Deck v0.1 is in testing.',
  previewAlt:
    'Starbay Deck. Your workstation. At your command. Beside the words, the sunrise through three windows, above a long curved console.',
  repo: 'https://github.com/starbayhq/deck',
  omarchy: 'https://omarchy.org/',
  maker: {
    name: 'Arpit Jalan',
    website: 'https://www.arpitjalan.com/',
    github: 'https://github.com/arpitjalan',
    x: '@arpitjalan'
  }
} as const;

export const docs = `${site.repo}/blob/main/docs`;

/** The first three also appear in the header. All six have a section in this order. */
export const parts = [
  {
    id: 'hatchway',
    name: 'Hatchway',
    kind: 'The launcher',
    tagline: 'Your launcher. Everything within reach.',
    summary: 'Press a key and type a few letters to open an app, find a file or paste something you copied earlier.',
    when: 'Off until you turn it on',
    repo: 'https://github.com/starbayhq/hatchway'
  },
  {
    id: 'systems',
    name: 'Systems',
    kind: 'System monitor',
    tagline: 'Your computer. At a glance.',
    summary: 'See which apps are busy and whether they’re waiting for the processor, memory or a drive.',
    when: 'Install separately',
    repo: 'https://github.com/starbayhq/systems',
    install: 'https://github.com/starbayhq/systems/blob/main/INSTALL.md'
  },
  {
    id: 'flight-kit',
    name: 'Flight Kit',
    kind: 'Your settings',
    summary: 'A folder of text files that says which apps you want and how they are set up.',
    when: 'Yours to add',
    repo: 'https://github.com/starbayhq/deck/tree/main/flight-kit'
  },
  {
    id: 'dockside',
    name: 'Dockside',
    kind: 'The dock',
    tagline: 'Your dock. Everything in its place.',
    summary: 'A row of icons along the bottom that shows which apps are open, and where.',
    when: 'Off until you turn it on',
    repo: 'https://github.com/starbayhq/dockside'
  },
  {
    id: 'starship-dawn',
    name: 'Starship Dawn',
    kind: 'The theme',
    summary: 'The colors of everything on your desktop, from the terminal to the line around a window.',
    when: 'On when you install Deck',
    repo: 'https://github.com/starbayhq/starship-dawn'
  },
  {
    id: 'comet',
    name: 'Comet',
    kind: 'The cursor',
    tagline: 'Your cursor. Always in sight.',
    summary: 'A mouse pointer that you can find at a glance.',
    when: 'Off until you turn it on',
    repo: 'https://github.com/starbayhq/comet'
  }
] as const;

export type PartId = (typeof parts)[number]['id'];

/** Starbay and its projects, for the footer. */
export const starbay = {
  name: 'Starbay',
  url: 'https://www.starbayhq.com',
  what: 'The home of all four',
  tagline: 'Build your starship. Call it home.',
  /** In the order of Starbay’s homepage. */
  projects: [
    { name: 'Pilot', url: 'https://pilot.starbayhq.com', what: 'Your AI agent' },
    { name: 'Outpost', url: 'https://outpost.starbayhq.com', what: 'Your always-on server' },
    { name: 'Logbook', url: 'https://logbook.starbayhq.com', what: 'Your notebook' },
    { name: 'Deck', url: 'https://deck.starbayhq.com', what: 'Your Linux workstation' }
  ]
} as const;
