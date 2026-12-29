<?php

// Only the keys this app sets: Mailcoach merges its packaged config underneath.
// Its check page needs both values, so one alone leaves the check off.
$key = env('MAILCOACH_TURNSTILE_KEY');
$secret = env('MAILCOACH_TURNSTILE_SECRET');
$enabled = filled($key) && filled($secret);

return [
    'turnstile_key' => $enabled ? $key : '',
    'turnstile_secret' => $enabled ? $secret : '',
];
