require('dotenv').config();

const { readFile } = require('node:fs/promises');
const path = require('node:path');
const mysql = require('mysql2/promise');

async function migrate() {
  const database = process.env.DB_NAME;
  if (!database) {
    throw new Error('DB_NAME must be set before running migrations.');
  }

  const connection = await mysql.createConnection({
    host: process.env.DB_HOST || 'ekafy-mariadb',
    port: Number.parseInt(process.env.DB_PORT || '3306', 10),
    user: process.env.DB_USER || 'ekafy_admin',
    password: process.env.DB_PASSWORD || '',
    database,
    multipleStatements: true,
    charset: 'utf8mb4',
  });

  try {
    const schemaPath = path.resolve(process.cwd(), 'database/init/01_schema.sql');
    const schema = await readFile(schemaPath, 'utf8');
    await connection.query(schema);

    await connection.query(
      `ALTER TABLE users
       MODIFY role ENUM('CUSTOMER', 'TECHNICIAN', 'USER', 'ADMIN') NOT NULL DEFAULT 'USER'`
    );
    await connection.query(
      `UPDATE users SET role = 'USER' WHERE role IN ('CUSTOMER', 'TECHNICIAN')`
    );
    await connection.query(
      `ALTER TABLE users MODIFY role ENUM('USER', 'ADMIN') NOT NULL DEFAULT 'USER'`
    );

    const profileColumns = [
      ['avatar_url', 'VARCHAR(255) NULL AFTER phone'],
      ['qualifications', 'TEXT NULL AFTER bio'],
      ['reference_links', 'JSON NULL AFTER qualifications'],
      ['kyc_submitted_at', 'DATETIME NULL AFTER verification_status'],
      ['kyc_rejection_reason', 'VARCHAR(500) NULL AFTER kyc_submitted_at'],
      ['service_radius', 'INT NOT NULL DEFAULT 15 AFTER longitude'],
      ['quote_credits', 'INT NOT NULL DEFAULT 0 AFTER service_radius'],
      ['starter_credits_granted', 'BOOLEAN NOT NULL DEFAULT FALSE AFTER quote_credits'],
      ['featured_until', 'DATETIME NULL AFTER starter_credits_granted'],
      ['subscription_plan_code', 'VARCHAR(50) NULL AFTER featured_until'],
      ['subscription_expires_at', 'DATETIME NULL AFTER subscription_plan_code'],
      ['subscription_quotes_remaining', 'INT NULL AFTER subscription_expires_at'],
      ['priority_alerts_until', 'DATETIME NULL AFTER subscription_quotes_remaining'],
    ];
    for (const [columnName, definition] of profileColumns) {
      const [columns] = await connection.execute(
        `SELECT COUNT(*) AS count
         FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'technician_profiles' AND COLUMN_NAME = ?`,
        [database, columnName]
      );
      if (columns[0].count === 0) {
        await connection.query(
          `ALTER TABLE technician_profiles ADD COLUMN ${columnName} ${definition}`
        );
      }
    }
    for (const [columnName, definition] of [
      ['latitude', 'DECIMAL(10, 8) NULL AFTER avatar_url'],
      ['longitude', 'DECIMAL(11, 8) NULL AFTER latitude'],
    ]) {
      const [columns] = await connection.execute(
        `SELECT COUNT(*) AS count
         FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'customer_profiles' AND COLUMN_NAME = ?`,
        [database, columnName]
      );
      if (columns[0].count === 0) {
        await connection.query(
          `ALTER TABLE customer_profiles ADD COLUMN ${columnName} ${definition}`
        );
      }
    }
    const [locationLabelColumn] = await connection.execute(
      `SELECT COUNT(*) AS count
       FROM information_schema.COLUMNS
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'service_requests' AND COLUMN_NAME = 'location_label'`,
      [database]
    );
    if (locationLabelColumn[0].count === 0) {
      await connection.query(
        'ALTER TABLE service_requests ADD COLUMN location_label VARCHAR(255) NULL AFTER description'
      );
    }

    for (const [columnName, placement] of [
      ['start_date', 'AFTER location_label'],
      ['end_date', 'AFTER start_date'],
    ]) {
      const [columns] = await connection.execute(
        `SELECT COUNT(*) AS count
         FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'service_requests' AND COLUMN_NAME = ?`,
        [database, columnName]
      );
      if (columns[0].count === 0) {
        await connection.query(
          `ALTER TABLE service_requests ADD COLUMN ${columnName} DATE NULL ${placement}`
        );
      }
    }

    const [storageBucketColumn] = await connection.execute(
      `SELECT COUNT(*) AS count
       FROM information_schema.COLUMNS
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'storage_files' AND COLUMN_NAME = 'storage_bucket'`,
      [database]
    );
    if (storageBucketColumn[0].count === 0) {
      await connection.query(
        'ALTER TABLE storage_files ADD COLUMN storage_bucket VARCHAR(255) NULL AFTER storage_provider'
      );
    }
    if (process.env.S3_BUCKET_NAME) {
      await connection.execute(
        `UPDATE storage_files SET storage_bucket = ?
         WHERE storage_provider IN ('s3', 'r2') AND storage_bucket IS NULL`,
        [process.env.S3_BUCKET_NAME]
      );
    }

    await connection.query(
      `INSERT INTO customer_profiles (user_id, name, phone, avatar_url)
       SELECT u.id, COALESCE(tp.name, SUBSTRING_INDEX(u.email, '@', 1)), tp.phone, tp.avatar_url
       FROM users u
       LEFT JOIN technician_profiles tp ON tp.user_id = u.id
       LEFT JOIN customer_profiles cp ON cp.user_id = u.id
       WHERE u.role = 'USER' AND cp.id IS NULL`
    );
    await connection.query(
      `INSERT INTO technician_profiles (user_id, name, phone, avatar_url, verification_status)
       SELECT u.id, COALESCE(cp.name, SUBSTRING_INDEX(u.email, '@', 1)), cp.phone, cp.avatar_url, 'PENDING'
       FROM users u
       LEFT JOIN customer_profiles cp ON cp.user_id = u.id
       LEFT JOIN technician_profiles tp ON tp.user_id = u.id
       WHERE u.role = 'USER' AND tp.id IS NULL`
    );

    const starterCredits = Math.max(
      1,
      Number.parseInt(process.env.STARTER_QUOTE_CREDITS || '5', 10) || 5
    );
    await connection.execute(
      `UPDATE technician_profiles
       SET quote_credits = quote_credits + ?, starter_credits_granted = TRUE
       WHERE verification_status IN ('BASIC_VERIFIED', 'TRUSTED', 'PRO')
         AND starter_credits_granted = FALSE`,
      [starterCredits]
    );

    const indexes = [
      ['technician_profiles', 'idx_tech_search', '(verification_status, is_available, featured_until, subscription_expires_at)'],
      ['service_requests', 'idx_req_discovery', '(status, end_date, latitude, longitude)'],
      ['service_requests', 'idx_req_customer', '(customer_id, created_at)'],
      ['quotes', 'idx_quotes_req_tech', '(request_id, technician_id)'],
      ['jobs', 'idx_jobs_customer', '(customer_id, status, created_at)'],
      ['jobs', 'idx_jobs_tech', '(technician_id, status, created_at)'],
      ['notifications', 'idx_notif_user', '(user_id, is_read, created_at)'],
      ['monetization_transactions', 'idx_monetization_tx', '(technician_id, status, created_at)'],
    ];
    for (const [tableName, indexName, columnsSql] of indexes) {
      const [existingIndex] = await connection.execute(
        `SELECT COUNT(*) AS count
         FROM information_schema.STATISTICS
         WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND INDEX_NAME = ?`,
        [database, tableName, indexName]
      );
      if (existingIndex[0].count === 0) {
        await connection.query(
          `CREATE INDEX ${indexName} ON ${tableName} ${columnsSql}`
        );
      }
    }

    console.log(`Database schema and seed data applied to "${database}".`);
  } finally {
    await connection.end();
  }
}

migrate().catch((error) => {
  console.error('Database migration failed:', error);
  process.exitCode = 1;
});
