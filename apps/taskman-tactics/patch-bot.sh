#!/bin/bash
# Build step: changes to tt-sherlock that have no setting. Stops the build if the code has moved.
set -euo pipefail
bot=$1 map_url=${2%/}
sync=$bot/app/Tasks/DiscordStructureSyncTask.php
message=$bot/app/Discord/Submissions/SubmissionMessage.php

# Discord links go to our map, not the original event's.
grep -qF 'https://map.taskman-tactics.win' "$sync"
grep -qF 'https://map.taskman-tactics.win' "$message"
sed -i "s#https://map\.taskman-tactics\.win#$map_url#g" "$sync" "$message"

# The two channels it adds to each team's category get that category's permissions.
# Without this, everyone in the server can see them even when the category is private.
for name in tasker-submissions bank-screenshots; do
  NAME=$name perl -0pi -e '
    $n = s/(create\(\[\n\s+\x27name\x27 => \x27$ENV{NAME}\x27,\n\s+\x27type\x27 => Channel::TYPE_GUILD_TEXT,\n(\s+)\x27parent_id\x27 => \$sectionId,\n)/$1$2\x27permission_overwrites\x27 => \$this->categoryPermissionOverwrites(\$guild, \$sectionId) ?? [],\n/;
    END { $? = 1 unless $n == 1 }
  ' "$sync"
done
