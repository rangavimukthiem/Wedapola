ALTER TABLE technician_profiles
    ADD COLUMN IF NOT EXISTS quote_credits INT NOT NULL DEFAULT 0 AFTER service_radius,
    ADD COLUMN IF NOT EXISTS starter_credits_granted BOOLEAN NOT NULL DEFAULT FALSE AFTER quote_credits,
    ADD COLUMN IF NOT EXISTS featured_until DATETIME NULL AFTER starter_credits_granted,
    ADD COLUMN IF NOT EXISTS subscription_plan_code VARCHAR(50) NULL AFTER featured_until,
    ADD COLUMN IF NOT EXISTS subscription_expires_at DATETIME NULL AFTER subscription_plan_code,
    ADD COLUMN IF NOT EXISTS subscription_quotes_remaining INT NULL AFTER subscription_expires_at,
    ADD COLUMN IF NOT EXISTS priority_alerts_until DATETIME NULL AFTER subscription_quotes_remaining;

CREATE TABLE IF NOT EXISTS monetization_plans (
    id INT AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    type ENUM('CREDIT_BUNDLE', 'VISIBILITY_BOOST', 'SUBSCRIPTION') NOT NULL,
    name_en VARCHAR(120) NOT NULL,
    name_si VARCHAR(120),
    description_en VARCHAR(255) NOT NULL,
    price_lkr DECIMAL(10, 2) NOT NULL,
    credits_amount INT NOT NULL DEFAULT 0,
    boost_days INT NOT NULL DEFAULT 0,
    subscription_days INT NOT NULL DEFAULT 0,
    monthly_quote_limit INT NULL,
    priority_alerts BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    display_order INT NOT NULL DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS monetization_transactions (
    id INT AUTO_INCREMENT PRIMARY KEY,
    technician_id INT NOT NULL,
    plan_code VARCHAR(50) NULL,
    transaction_type ENUM('STARTER_GRANT', 'CREDIT_PURCHASE', 'BOOST_PURCHASE', 'SUBSCRIPTION_PURCHASE', 'QUOTE_DEDUCTION', 'ADMIN_ADJUSTMENT') NOT NULL,
    amount_lkr DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    credits_delta INT NOT NULL DEFAULT 0,
    payment_method ENUM('FREE', 'LANKA_QR', 'CARD', 'BANK_TRANSFER', 'WALLET') NOT NULL DEFAULT 'FREE',
    payment_reference VARCHAR(120) NULL,
    status ENUM('PENDING', 'COMPLETED', 'REJECTED') NOT NULL DEFAULT 'COMPLETED',
    notes VARCHAR(255) NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (technician_id) REFERENCES technician_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
