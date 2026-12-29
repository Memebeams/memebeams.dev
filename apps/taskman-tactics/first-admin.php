<?php

// Creates the first admin from FIRST_ADMIN_EMAIL / FIRST_ADMIN_PASSWORD when there are
// none, so the public default login in tt-admin's seeder is never used.
require '/app/admin/vendor/autoload.php';
$app = require '/app/admin/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

if (App\Models\Admin::withTrashed()->exists()) {
    exit(0);
}
$email = getenv('FIRST_ADMIN_EMAIL') ?: '';
$password = getenv('FIRST_ADMIN_PASSWORD') ?: '';
if (! filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($password) < 12) {
    fwrite(STDERR, "[setup] Set FIRST_ADMIN_EMAIL and a FIRST_ADMIN_PASSWORD of 12+ characters.\n");
    exit(1);
}
try {
    App\Models\Admin::query()->create([
        'name' => 'Admin', 'email' => $email, 'password' => $password, 'email_verified_at' => now(),
        'avatar_url' => 'https://ui-avatars.com/api/?name=Admin&background=0D8ABC&color=fff',
    ]);
} catch (Throwable $e) {
    // Laravel's handler would end with exit code 0, so stop the start-up here instead.
    fwrite(STDERR, '[setup] Could not create the first admin: '.get_class($e)."\n");
    exit(1);
}
echo "[setup] First admin created.\n";
