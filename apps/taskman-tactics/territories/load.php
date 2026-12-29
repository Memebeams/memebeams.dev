<?php

// Adds the reviewed territories, regions and borders to Taskman Tactics.
//   php load.php territories.json              shows what would change, changes nothing
//   php load.php territories.json --apply      makes the changes, all or nothing
//   ... --owners                               also gives each team its starting territories
// Territories already in the game keep their tasks, defence, owner and Discord channel,
// apart from two attack rolls that the bot can't read.
// Use --owners only when the event starts: holding points count from that moment.
require (getenv('TT_ADMIN_DIR') ?: '/app/admin').'/vendor/autoload.php';
$app = require (getenv('TT_ADMIN_DIR') ?: '/app/admin').'/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

use App\Models\{Region, Task, Team, Territory};
use Illuminate\Support\Facades\DB;

$plan = json_decode(file_get_contents($argv[1]), true, flags: JSON_THROW_ON_ERROR);
$apply = in_array('--apply', $argv, true);
$owners = in_array('--owners', $argv, true);
$say = fn (string $line) => print("$line\n");

try {
    DB::beginTransaction();

    foreach ($plan['rename_regions'] as $from => $to) {
        if (($region = Region::firstWhere('name', $from)) && ! Region::where('name', $to)->exists()) {
            $region->update(['name' => $to]);
            $say("Rename region $from to $to");
        }
    }
    foreach ($plan['regions'] as $name) {
        if (! Region::where('name', $name)->exists()) {
            $section = $plan['discord_sections'][$name] ?? null;
            Region::create(['name' => $name, 'discord_section_id' => $section]);
            $say("Add region $name".($section ? '' : ' (no Discord category ID: the bot will make a public one)'));
        }
    }
    $regionIds = Region::pluck('id', 'name');

    foreach ($plan['territories'] as $slug => $t) {
        $regionId = $regionIds[$t['region']];
        if ($territory = Territory::firstWhere('slug', $slug)) {
            if ($territory->region_id !== $regionId) {
                $territory->update(['region_id' => $regionId]);
                $say("Move {$t['name']} to {$t['region']}");
            }

            continue;
        }
        $territory = Territory::create([
            'region_id' => $regionId, 'name' => $t['name'], 'slug' => $slug,
            'base_hitpoints' => $t['base'], 'max_hitpoints' => $t['max'], 'current_hitpoints' => $t['base'],
        ]);
        $tasks = 0;
        foreach ($t['activities'] ?? [] as $activityName => $a) {
            $activity = $territory->activities()->create(['name' => $activityName, 'kph' => $a['kph'], 'notes' => $a['notes']]);
            foreach ($a['tasks'] as $taskName => $task) {
                $activity->tasks()->create([
                    'name' => $taskName, 'drop_table' => $task['table'],
                    'drop_rate_numerator' => $task['num'], 'drop_rate_denominator' => $task['den'],
                    'attack_roll' => $task['roll'], 'strategy' => $task['mg'] ? 'machine-gun' : 'regular',
                    'notes' => $task['notes'],
                ]);
                $tasks++;
            }
        }
        $say("Add {$t['name']} to {$t['region']}: ".($t['neutral'] ? 'neutral' : "$tasks tasks, defence {$t['base']}/{$t['max']}"));
    }

    $ids = Territory::pluck('id', 'slug');
    $neighbours = array_fill_keys(array_keys($plan['territories']), []);
    foreach ($plan['borders'] as [$a, $b]) {
        $neighbours[$a][] = $ids[$b];
        $neighbours[$b][] = $ids[$a];
    }
    $before = DB::table('territory_adjacencies')->count() / 2;
    foreach ($neighbours as $slug => $list) {
        Territory::firstWhere('slug', $slug)->syncAdjacentTerritories($list);
    }
    $say("Borders: $before before, ".(DB::table('territory_adjacencies')->count() / 2).' after');

    foreach ($plan['remove_regions_if_empty'] as $name) {
        if (($region = Region::firstWhere('name', $name)) && ! Territory::where('region_id', $region->id)->exists()) {
            $region->delete();
            $say("Remove empty region $name (its Discord category stays; delete it by hand)");
        }
    }

    // Rolls the bot can't read; approving these tasks would fail.
    foreach ($plan['fix_rolls'] as [$slug, $taskName, $from, $to]) {
        $activityIds = Territory::firstWhere('slug', $slug)->activities()->pluck('id');
        if (Task::whereIn('activity_id', $activityIds)->where(['name' => $taskName, 'attack_roll' => $from])->update(['attack_roll' => $to])) {
            $say("Fix the roll of $taskName in $slug: $from to $to");
        }
    }

    if ($owners) {
        $now = now();
        foreach ($plan['territories'] as $slug => $t) {
            if ($t['starting_team'] !== null) {
                $team = Team::findOrFail($t['starting_team']);
                Territory::firstWhere('slug', $slug)->update([
                    'captured_by_team_id' => $team->id, 'captured_at' => $now, 'last_awarded_points_at' => null,
                ]);
                $say("Give {$t['name']} to {$team->name}");
            }
        }
    }

    if ($apply) {
        DB::commit();
        $say('Done.');
    } else {
        DB::rollBack();
        $say('Preview only, nothing was changed. Add --apply to make these changes.');
    }
} catch (Throwable $e) {
    DB::rollBack();
    fwrite(STDERR, 'Stopped, nothing was changed: '.$e->getMessage()."\n");
    exit(1);
}
