CREATE TABLE `bridge_devices` (
	`id` text PRIMARY KEY NOT NULL,
	`token_hash` text NOT NULL,
	`user_id` text NOT NULL,
	`created_at` integer NOT NULL,
	`expires_at` integer NOT NULL,
	`last_sync` integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX `bridge_devices_token_hash_unique` ON `bridge_devices` (`token_hash`);--> statement-breakpoint
CREATE TABLE `bridge_pairs` (
	`code_hash` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`challenge` text NOT NULL,
	`expires_at` integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE `health_samples` (
	`key` integer PRIMARY KEY AUTOINCREMENT NOT NULL,
	`sample_id` text NOT NULL,
	`user_id` text NOT NULL,
	`start_date` text NOT NULL,
	`payload` text NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX `health_user_sample` ON `health_samples` (`user_id`,`sample_id`);