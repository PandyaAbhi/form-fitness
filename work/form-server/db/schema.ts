import { sqliteTable, text, integer, uniqueIndex } from 'drizzle-orm/sqlite-core';
export const profiles=sqliteTable('profiles',{userId:text('user_id').primaryKey(),payload:text('payload').notNull(),revision:integer('revision').notNull().default(1),updatedAt:integer('updated_at').notNull()});
export const oauthStates=sqliteTable('oauth_states',{state:text('state').primaryKey(),userId:text('user_id').notNull(),verifier:text('verifier').notNull(),expiresAt:integer('expires_at').notNull()});
export const connections=sqliteTable('oura_connections',{userId:text('user_id').primaryKey(),encrypted:text('encrypted').notNull(),expiresAt:integer('expires_at').notNull(),lockUntil:integer('lock_until').notNull().default(0)});
export const summaries=sqliteTable('wearable_summaries',{userId:text('user_id').primaryKey(),payload:text('payload').notNull(),updatedAt:integer('updated_at').notNull()});
export const photos=sqliteTable('photos',{key:text('key').primaryKey(),userId:text('user_id').notNull(),date:text('date').notNull(),contentType:text('content_type').notNull(),size:integer('size').notNull()});
export const bridgePairs=sqliteTable('bridge_pairs',{codeHash:text('code_hash').primaryKey(),userId:text('user_id').notNull(),challenge:text('challenge').notNull(),expiresAt:integer('expires_at').notNull()});
export const bridgeDevices=sqliteTable('bridge_devices',{id:text('id').primaryKey(),tokenHash:text('token_hash').notNull().unique(),userId:text('user_id').notNull(),createdAt:integer('created_at').notNull(),expiresAt:integer('expires_at').notNull(),lastSync:integer('last_sync').notNull().default(0)});
export const healthSamples=sqliteTable('health_samples',{key:integer('key').primaryKey({autoIncrement:true}),sampleId:text('sample_id').notNull(),userId:text('user_id').notNull(),startDate:text('start_date').notNull(),payload:text('payload').notNull()},t=>[uniqueIndex('health_user_sample').on(t.userId,t.sampleId)]);

export const routeLimits=sqliteTable('route_limits',{key:text('key').primaryKey(),untilAt:integer('until_at').notNull()});
