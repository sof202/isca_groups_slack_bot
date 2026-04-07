# Slack bot for ISCA groups status

So ISCA is not always able to properly set groups due to possibly some kind of
connection error to the DC for AD authentication (no idea for now). This is
obviously rather annoying. Instead, I'd rather just have some dashboard that
tells me if ISCA is actually working. The way I've decided to do this is by
sending a HTTP POST to a slack bot (via their api) where the slack bot can use
block kit to make a pretty little dashboard into some channel on CDEG.

This works for a one time thing, but we want the bot to continuously be
updated. On the bot side, it knows the message id of the dashboard, so it can
just update said message (rather than just flood a channel with messages). On
the script side, I would prefer to use a cron job, but that cannot happen. So
instead I run the script as a sort of cron job (with sleep commands to control
time) and run it with `nohup` (so it can run in the background forever). Is 
this good practice on a HPC? Hell no. But you guys have left me with no other
options.

In terms of the actual logic, all I'm doing is sending off a script to SLURM
that simply gets the number of groups that are set. If there are not enough,
then the problem mentioned above is happening on that node. Considering all
nodes break at the same time, this is sufficient to see if all nodes are
'broken' or not.

There is also some rare occurences where groups are indeed set, but with the
wrong gids? This gets `groups` all upset. I've decided to log this properly
and address it when it crops up.

## Setup

You'll need to create a file called `.slack_config` that has the format:

```
export SLACK_TOKEN="" # token for the bot
export CHANNEL_ID=""  # channel id
```

You'll also need to invite the bot (and create the bot) to the channel.

## Starting

You need to run the bot script with `nohup` like this:

```
nohup ./isca_bot.sh 2>&1 1>logs/slurm_cron.log &
```

## Future

I don't really care right now, but if anyone else would ever need to run this,
they would need to update the script paths possibly (unless they want to use
the same directory name as me).

You'd also want to replace the `getNode` command that is used in the bot
script. This is a custom command that I've created that retrieves the node
for a particular job (provided only 1 node was requested). This can be replaced
by some grep and awk command piping.
