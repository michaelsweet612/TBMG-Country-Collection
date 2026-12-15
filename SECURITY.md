# Security

This is a Garry's Mod addon, so there's no website or server to break into. The things that could actually go wrong are on your game server: someone being able to change settings who shouldn't, a way to crash the server with a bad net message, or a way to run console commands they shouldn't.

## Reporting a problem

Please don't post it in a public issue if it could be abused.

Use the **Report a vulnerability** button under the Security tab of this repo. That sends it to me privately. If that button isn't there for some reason, open a normal issue that just says you have a security problem (no details) and I'll get in touch.

Helpful things to include: what you did, what happened, and which file or net message is involved if you know.

## What I'll do

I'll read it as soon as I can, usually within a week. If it's real I'll fix it, put out a new release, and say thanks in the notes unless you'd rather I didn't.

## Which versions get fixes

Only the newest release. Update to the latest one.

## Things that are already locked down

- Only the server owner (the host in singleplayer, or a superadmin) can change TBMG settings. The server checks this itself, not just the menu.
- Settings are only accepted for a fixed list of console variables.

If you find a way around either of those, that's exactly what I want to hear about.
