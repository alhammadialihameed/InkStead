<?php
// SPDX-License-Identifier: GPL-3.0-or-later
require __DIR__ . '/lib.php';
header('Content-Type: application/json');
header('Cache-Control: no-store');
function reply(int $status, array $body): never { http_response_code($status); echo json_encode($body); exit; }
const FAILED = ['error' => "That didn't work. Please try again."];

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') reply(405, ['error' => 'Use POST']);
$origin = parse_url($_SERVER['HTTP_ORIGIN'] ?? '', PHP_URL_HOST);
if ($origin !== explode(':', $_SERVER['HTTP_HOST'] ?? '')[0]) reply(403, ['error' => 'Wrong origin']);
$data = json_decode(file_get_contents('php://input', false, null, 0, 4096), true);
if (!is_array($data)) reply(400, ['error' => 'Invalid request']);
if (!empty($data['website'])) reply(200, ['ok' => true]); // honeypot

$text = fn($k) => is_string($data[$k] ?? null) ? $data[$k] : '';
$email = strtolower(trim($text('email')));
// Plain addresses only: this value goes into the SMTP envelope.
if (strlen($email) > 254 || !preg_match('/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/D', $email)) reply(400, ['error' => 'Enter a valid email address.']);
$device = $text('device');
if (!in_array($device, ['ipad', 'iphone', 'android-tablet', 'android-phone', 'harmonyos'], true)) reply(400, ['error' => 'Pick your device.']);
$source = in_array($text('source'), ['x', 'reddit', 'threads', 'tiktok', 'instagram', 'github'], true) ? $text('source') : 'direct';

try {
    // Decide under the lock, send after releasing it.
    $token = with_list(function (array &$list) use ($email, $device, $source) {
        $now = time();
        $row = $list[$email] ?? ['device' => $device, 'source' => $source, 'at' => $now, 'token' => bin2hex(random_bytes(20)), 'confirmed' => null, 'sent' => []];
        if ($row['confirmed']) return null;
        // At most one mail per address per hour, three in total, and 60 an hour over everyone.
        $recent = 0;
        foreach ($list as $other) foreach ($other['sent'] as $time) if ($time > $now - 3600) $recent++;
        if (count($row['sent']) >= 3 || ($row['sent'] && end($row['sent']) > $now - 3600) || $recent >= 60) {
            if ($recent >= 60) error_log('waitlist: hourly mail limit reached');
            $list[$email] = $row;
            return null;
        }
        $row['sent'][] = $now;
        $list[$email] = $row;
        return $row['token'];
    });
    if ($token) {
        $confirm = "https://inkstead.org/api/confirm.php?t=$token";
        $remove = "https://inkstead.org/api/unsubscribe.php?t=$token";
        $plain = <<<TEXT
Join the alpha waitlist.

Thanks for signing up to try Inkstead. Open the link below and select "Confirm my spot" to finish joining the waitlist.
$confirm

We'll email you when Inkstead is ready to try.

Didn't sign up? We'll delete your unconfirmed address within 7 days.
Remove it now: $remove

Inkstead · Made in Europe, Belgium
TEXT;
        $html = <<<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="supported-color-schemes" content="light dark">
<title>Confirm your spot on the Inkstead waitlist</title>
<style>
@media (prefers-color-scheme:dark) {
  .outer {background:#10141a!important}
  .letter {background:#191f2a!important;color:#f6f8ff!important}
  .muted {color:#b6c1d5!important}
}
@media (max-width:480px) {
  .inner {padding:20px!important}
  .heading {font-size:30px!important}
}
</style>
</head>
<body class="outer" style="margin:0;padding:0;background:#eef3fc">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" class="outer" style="background:#eef3fc">
<tr><td align="center" style="padding:16px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Arial,sans-serif">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" class="letter" style="max-width:510px;background:#fff;color:#141d2e;border-radius:24px">
<tr><td class="inner" align="left" style="padding:36px;font-size:16px;line-height:1.55">
<div style="font:bold 23px Georgia,serif;letter-spacing:-.7px"><img width="40" height="40" src="https://inkstead.org/assets-v20261215/mail-mark.png" alt="" style="vertical-align:middle;margin-right:10px">Inkstead</div>
<h1 class="heading" style="font:bold 38px/1.13 Georgia,serif;letter-spacing:-1.4px;margin:32px 0 16px">Join the alpha waitlist.</h1>
<p style="margin:0 0 22px">Thanks for signing up to try Inkstead. Open the page below and select <strong>Confirm my spot</strong> to finish joining the waitlist.</p>
<a href="$confirm" style="display:inline-block;background:#1f5eff;color:#fff;border-radius:36px;padding:13px 23px;font-size:15px;font-weight:600;text-decoration:none">Continue to Inkstead &rarr;</a>
<p style="font-size:15px;margin:22px 0 0">We’ll email you when Inkstead is ready to try.</p>
<p class="muted" style="border-top:1px solid #8794ab50;color:#556278;margin:28px 0 0;padding-top:20px;font-size:13px">Didn’t sign up? We’ll delete your unconfirmed address within 7 days. You can also <a class="muted" href="$remove" style="color:#556278">remove it now</a>.</p>
</td></tr>
</table>
<div class="muted" style="padding:16px 0;font-size:12px;color:#556278">Inkstead &nbsp; · &nbsp; Made in Europe, Belgium</div>
</td></tr>
</table>
</body>
</html>
HTML;
        try {
            send_mail($email, 'Confirm your spot on the Inkstead waitlist', $plain, $html, $remove);
        } catch (Throwable $e) {
            // Let the person try again straight away.
            with_list(function (array &$list) use ($email) { if (isset($list[$email])) array_pop($list[$email]['sent']); });
            throw $e;
        }
    }
} catch (Throwable $e) {
    error_log('waitlist: ' . $e->getMessage());
    reply(500, FAILED);
}
// The same answer for new, known and limited addresses, so nobody can probe the list.
reply(200, ['ok' => true]);
