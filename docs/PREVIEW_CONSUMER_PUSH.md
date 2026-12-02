# Preview update push

The consumer worker uses separate device registrations and Expo credentials. Users opt in using an approved beta account. The installed app stores an installation ID and a revocation key. The Expo access token and worker key stay on the server.

After approval, apply 202612020003 through 202612020008 in order, skipping already-applied migrations. Configure the Preview Expo project for Android FCM and set the Edge Function secrets `CONSUMER_EXPO_ACCESS_TOKEN` and `CONSUMER_PUSH_WORKER_KEY`. Deploy using the manual `Deploy beta-consumer-push to Supabase` workflow on main. Schedule a POST to `/functions/v1/beta-consumer-push` every minute with the worker key in the Authorization bearer header. Store the key in the scheduler’s secret store and omit request headers from logs.

An exact compatible OTA publication queues one job per eligible installation. The worker claims only live, approved subscriptions and checks quiet hours in the last reported time zone. Expired jobs are not sent. Expo delivery attempts with ambiguous results are not retried, to avoid duplicate alerts. Provider receipts can be retried and an invalid receipt only removes the same token that was sent. An already accepted Expo request may still deliver after opt-out. Offline opt-out retries on the app’s next foreground visit.
