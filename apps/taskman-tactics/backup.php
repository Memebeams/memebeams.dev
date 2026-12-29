<?php

// Writes a consistent copy of the live database and keeps the newest eight.
[$db, $dir] = [$argv[1], $argv[2]];
is_dir($dir) || mkdir($dir, 0700, true);
$pdo = new PDO("sqlite:$db", options: [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_TIMEOUT => 30]);
$pdo->exec('VACUUM INTO '.$pdo->quote("$dir/tt-".gmdate('Ymd-His').'.sqlite'));
$files = glob("$dir/tt-*.sqlite");
rsort($files);
array_map('unlink', array_slice($files, 8));
