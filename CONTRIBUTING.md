# Contributing

Thanks for wanting to help. This is a one person hobby project, so things move at hobby speed, but I do read everything.

## Bugs

Open an issue. The more specific the better: what you did right before it broke, what you expected, what happened, and any red errors from the console. Say whether you were in singleplayer or on a server, and which map.

## Ideas

Open an issue too. Small ideas are easier for me to say yes to than huge ones.

## Code

1. Fork the repo and make a branch.
2. Keep changes small. One fix or one feature per pull request.
3. Follow the style that's already in the file you're changing.
4. Try it in game before you send it. Say what you tested.

A few rules the addon relies on:

- Keep the folder name `npc_grigori_brother`.
- Don't change what stock Half-Life 2 NPCs spawn with.
- Every net message has to be registered with `util.AddNetworkString`.
- Client files must not call `:Health()`.
- Don't put the old `mcpd_police` addon back in. It conflicts.

The scripts in `tools/` are what I used to build the models and icons. You don't need them to work on the Lua.

## Behaving

Be decent to people. See the [code of conduct](CODE_OF_CONDUCT.md).

## License

By sending a contribution you agree it can be released under the [MIT license](LICENSE) like the rest of the project.
