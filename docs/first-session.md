# Watch a first session

A script for the person running the [newcomer session](release.md#4-watch-a-first-session). It shows whether someone who has never seen Deck can set it up from the public README, turn on the plugins, make one change and undo it all. Allow an hour. **Don't show this page to the participant.**

## Before they arrive

- **The person.** Someone who is comfortable opening a terminal and has never used Deck or watched it being set up. Nobody can be a newcomer twice, so a repeat needs someone new.
- **The computer.** A fresh, x86-64 Omarchy install with nothing to lose, signed in and online. Use the Omarchy release that a newcomer would get today. Run the [VM trial](release.md#repeat-the-public-vm-trial) first, because it updates its guest to that release. An x86-64 laptop also covers the [hardware check](#on-a-laptop).
- **What is on the screen.** Only the browser, open at [github.com/starbayhq/deck](https://github.com/starbayhq/deck). Give them the computer's password on paper. Setup asks for it when it installs packages.
- **For you.** A clock and a copy of the [notes](#notes). Record no video, sound or names.

## Say this

> I'm testing Deck, not you. Please think out loud, especially when something is unclear. I'll stay quiet and take notes, and I can't answer questions about Deck until the end. You can stop at any time.

Then give them the goal and start the clock.

> Get your workstation looking like the two pictures on this page. Open the launcher from the first one. Then open your editor and a terminal, make the terminal text easier to read and put the size back. Show me what you'd keep.

**Say nothing for the first five minutes.** If they ask you something, answer "What would you try if I weren't here?" After that, step in only when they have been stuck for three minutes. Give one hint at a time and write down each one.

1. "Is there anything on the page about that?"
2. Name the README section.
3. Give the command or the file.

End the session if Deck changes something its preview didn't show, or if one of their files is lost.

## Watch for this

| Moment | Write down |
| --- | --- |
| Reading the README | What they click or run first, and the first place they pause |
| The first preview | Whether they read it, and what they think will change |
| Dawn is on, but the rest isn't | Whether they see that the first picture also needs the plugins, and the second needs the starter Flight Kit |
| Turning on the plugins | Whether they find `./enable.sh`, what they expect each one to change, what they answer when Dockside asks about Omarchy's dock, and how they open Hatchway |
| Setting up the kit | Whether they look at their copy first, and what they do about sudo or a missing Vulkan driver |
| Opening the editor and a terminal | How they find the shortcuts |
| Making the text bigger | The time from deciding to seeing it change, and whether they find the reload key |
| Putting it back | Whether they get there without running setup again |

**If they use Ctrl+Plus**, that's a fair answer. Let them finish, then say "Now make it stay that size after you restart the terminal" and time that edit instead.

When they are done, say "You've changed your mind about all of it. Put the computer back how it was." Watch whether they find both removals. Undoing Deck keeps a plugin that is on, so watch whether they follow the steps its preview gives for each one and then finish the undo.

## Ask at the end

1. What would you keep, and what would you remove first?
2. When were you least sure what was about to happen?
3. What is a Flight Kit, in your own words?
4. Would you run this on your own computer? What would stop you?

## Did it pass?

It passes when all of these are true.

- They set up Dawn, the plugins and the kit with nothing beyond the first hint.
- Before each yes, they could say roughly what would change.
- They found the text size, changed it, saw it change and put it back in under a minute, without running setup again.
- They opened Hatchway with its key and could point to the dock and the new cursor.
- Deck changed nothing outside its previews, and both removals kept their edits.
- No plugin was left on, and Omarchy's own dock was back the way it started.
- They named something they'd keep.

If one is missing, fix that step and repeat the session with someone new. [Hold the release](release.md#3-publish-the-preview) if setup needed something private, went beyond its preview or lost an edit.

## On a laptop

Do this yourself afterwards, before you wipe the computer. Record the display scale and whether the text is readable at it. Try the brightness, volume and battery controls. Play a video with sound. With a second screen at another scale, check the floating video there too.

## Notes

Get the versions from the computer with `omarchy version`, and with `git rev-parse --short HEAD` in its `deck` folder.

```text
Date:                       Deck revision:
Omarchy version:            Computer and display:

First pause, where and when:
Looks like the first picture after:      the second after:
Plugins turned on, and Dockside's answer:
Hints given (1, 2 or 3) and where:
Text size, deciding to seeing it:        changed and back:
Put everything back?        What was left:
Would keep:
Would remove first:
Least sure when:
Pass?                       Fix first:
```

Add a short summary without names to the [release results](release.md#guest-results) and tick the matching boxes there.
