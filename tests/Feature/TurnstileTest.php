<?php

namespace Tests\Feature;

use Illuminate\Support\Arr;
use Illuminate\Support\Env;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Queue;
use Illuminate\Testing\TestResponse;
use PHPUnit\Framework\Attributes\TestWith;
use Spatie\Mailcoach\Domain\Audience\Models\EmailList;
use Spatie\Mailcoach\Domain\Audience\Models\Subscriber;
use Tests\TestCase;

class TurnstileTest extends TestCase
{
    private const VARIABLES = ['MAILCOACH_TURNSTILE_KEY', 'MAILCOACH_TURNSTILE_SECRET'];

    protected function tearDown(): void
    {
        foreach (self::VARIABLES as $variable) {
            Env::getRepository()->clear($variable);
            unset($_SERVER[$variable], $_ENV[$variable]);
            putenv($variable);
        }

        parent::tearDown();
    }

    #[TestWith(['', ''])]
    #[TestWith(['test-key', ''])]
    #[TestWith(['', 'test-secret'])]
    public function test_sign_up_has_no_check_unless_both_variables_are_set(string $key, string $secret): void
    {
        $this->bootWith($key, $secret);
        Http::fake();

        $this->signUp()->assertOk()->assertViewIs('mailcoach::landingPages.confirmSubscription');

        $this->assertNull(Subscriber::query()->sole()->subscribed_at);
        Http::assertNothingSent();
    }

    public function test_a_post_without_an_answer_shows_the_check_page(): void
    {
        $this->bootWith('test-key', 'test-secret');

        $this->signUp()
            ->assertOk()
            ->assertViewIs('mailcoach::landingPages.turnstile')
            ->assertSee('data-sitekey="test-key"', false);

        $this->assertSame(0, Subscriber::query()->count());
    }

    #[TestWith([false, 0])]
    #[TestWith([true, 1])]
    public function test_only_an_accepted_answer_saves_an_unconfirmed_subscriber(bool $accepted, int $saved): void
    {
        $this->bootWith('test-key', 'test-secret');
        // Mailcoach asks Cloudflare only in production.
        $this->app['env'] = 'production';
        Http::fake(['challenges.cloudflare.com/*' => Http::response(['success' => $accepted])]);

        $this->signUp(['cf-turnstile-response' => 'test-answer'])
            ->assertOk()
            ->assertViewIs($accepted ? 'mailcoach::landingPages.confirmSubscription' : 'mailcoach::landingPages.turnstile');

        Http::assertSent(fn ($request) => $request['secret'] === 'test-secret' && $request['response'] === 'test-answer');
        $this->assertSame($saved, Subscriber::query()->whereNull('subscribed_at')->count());
        $this->assertSame($saved, Subscriber::query()->count());
    }

    public function test_the_other_mailcoach_settings_keep_their_packaged_values(): void
    {
        $this->bootWith('test-key', 'test-secret');
        $packaged = require base_path('vendor/spatie/laravel-mailcoach/config/mailcoach.php');
        // Mailcoach fills in the timezone itself while the app boots.
        $ours = ['turnstile_key', 'turnstile_secret', 'timezone'];

        $this->assertEquals(Arr::except($packaged, $ours), Arr::except(config('mailcoach'), $ours));
    }

    private function bootWith(string $key, string $secret): void
    {
        foreach (array_combine(self::VARIABLES, [$key, $secret]) as $variable => $value) {
            // Drop Dotenv's record of the variable so refreshApplication() does not reload .env over it.
            Env::getRepository()->clear($variable);
            $_SERVER[$variable] = $_ENV[$variable] = $value;
            putenv("{$variable}={$value}");
        }

        $this->refreshApplication();
        $this->artisan('migrate')->assertSuccessful();
        $this->withoutVite();
    }

    private function signUp(array $fields = []): TestResponse
    {
        Mail::fake();
        Queue::fake();
        // The default rule looks up DNS records.
        config(['mailcoach.audience.email_validation_rule' => 'email']);

        $list = EmailList::create([
            'name' => 'Test list',
            'allow_form_subscriptions' => true,
            'requires_confirmation' => true,
        ]);

        return $this->post(route('mailcoach.subscribe', $list->uuid), ['email' => 'someone@example.com'] + $fields);
    }
}
