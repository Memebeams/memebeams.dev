<?php

// Build step: the bot and the admin site write to the same SQLite file, so take the
// write lock when a transaction starts (IMMEDIATE), wait for it, and use WAL.
foreach (array_slice($argv, 1) as $file) {
    $code = file_get_contents($file);
    $code = preg_replace("/^\s*'transaction_mode' => .*\n/m", '', $code);
    $code = preg_replace(
        "/'busy_timeout' => null,(\s*)'journal_mode' => null,\s*'synchronous' => null,/",
        "'busy_timeout' => 10000,$1'journal_mode' => 'WAL',$1'synchronous' => 'NORMAL',$1'transaction_mode' => 'IMMEDIATE',",
        $code,
        1,
        $count,
    );
    if ($count !== 1) {
        fwrite(STDERR, "Could not find the SQLite settings in $file\n");
        exit(1);
    }
    file_put_contents($file, $code);
}
