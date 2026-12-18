<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('mailcoach_campaigns')) {
            Schema::table('mailcoach_campaigns', function (Blueprint $table) {
                if (! Schema::hasColumn('mailcoach_campaigns', 'blueprint_archived_at')) {
                    $table->timestamp('blueprint_archived_at')->nullable();
                }

                if (! Schema::hasColumn('mailcoach_campaigns', 'blueprint_kind')) {
                    $table->string('blueprint_kind')->default('email');
                }
            });
        }

        if (Schema::hasTable('mailcoach_content_items') && ! Schema::hasColumn('mailcoach_content_items', 'preview_text')) {
            Schema::table('mailcoach_content_items', function (Blueprint $table) {
                $table->string('preview_text')->nullable();
            });
        }

        if (! Schema::hasTable('mailcoach_editor_histories')) {
            Schema::create('mailcoach_editor_histories', function (Blueprint $table) {
                $table->id();
                $table->foreignId('content_item_id')->unique()->constrained('mailcoach_content_items')->cascadeOnDelete();
                $table->string('owner_type');
                $table->unsignedBigInteger('owner_id');
                $table->uuid('token');
                $table->char('revision', 64);
                $table->unsignedInteger('cursor')->default(0);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('mailcoach_editor_history_entries')) {
            Schema::create('mailcoach_editor_history_entries', function (Blueprint $table) {
                $table->id();
                $table->foreignId('history_id')->constrained('mailcoach_editor_histories')->cascadeOnDelete();
                $table->unsignedInteger('position');
                $table->longText('document');
                $table->unsignedInteger('bytes');
                $table->uuid('group_id')->nullable();
                $table->string('actor')->nullable();
                $table->string('source');
                $table->timestamps();
                $table->unique(['history_id', 'position']);
            });
        }

        if (! Schema::hasTable('mailcoach_subscriber_batches')) {
            Schema::create('mailcoach_subscriber_batches', function (Blueprint $table) {
                $table->id();
                $table->uuid('uuid')->unique();
                $table->foreignId('email_list_id')->constrained('mailcoach_email_lists')->cascadeOnDelete();
                $table->string('submitter_type');
                $table->string('submitter_id');
                $table->string('kind', 20);
                $table->string('idempotency_key', 64);
                $table->string('payload_hash', 64);
                $table->json('payload');
                $table->unsignedInteger('cursor')->default(0);
                $table->json('pending_effects')->nullable();
                $table->json('errors');
                $table->json('error')->nullable();
                $table->string('status', 20)->default('accepted');
                $table->timestamp('completed_at')->nullable();
                $table->timestamp('expires_at')->nullable()->index();
                $table->timestamps();
                $table->unique(['email_list_id', 'kind', 'idempotency_key'], 'mailcoach_subscriber_batches_idempotency');
                $table->index(['email_list_id', 'status'], 'mailcoach_subscriber_batches_list_status');
                $table->index(['status', 'created_at'], 'mailcoach_subscriber_batches_recovery');
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('mailcoach_subscriber_batches');
        Schema::dropIfExists('mailcoach_editor_history_entries');
        Schema::dropIfExists('mailcoach_editor_histories');

        if (Schema::hasTable('mailcoach_content_items') && Schema::hasColumn('mailcoach_content_items', 'preview_text')) {
            Schema::table('mailcoach_content_items', function (Blueprint $table) {
                $table->dropColumn('preview_text');
            });
        }

        if (Schema::hasTable('mailcoach_campaigns')) {
            Schema::table('mailcoach_campaigns', function (Blueprint $table) {
                if (Schema::hasColumn('mailcoach_campaigns', 'blueprint_kind')) {
                    $table->dropColumn('blueprint_kind');
                }

                if (Schema::hasColumn('mailcoach_campaigns', 'blueprint_archived_at')) {
                    $table->dropColumn('blueprint_archived_at');
                }
            });
        }
    }
};
