-- Trust User Monthly Plan (LKR 100/month: Ad-Free + Search/Job Boost + Priority Alerts)
INSERT IGNORE INTO monetization_plans (
    code, type, name_en, name_si, description_en, price_lkr, credits_amount, boost_days, subscription_days, monthly_quote_limit, priority_alerts, display_order
) VALUES (
    'TRUST_MONTHLY',
    'SUBSCRIPTION',
    'Trust Member Monthly',
    'මාසික විශ්වාසනීය සාමාජිකත්වය',
    'Ad-free experience across the app, higher search & job placement boost, priority alerts, and unlimited quotes for LKR 100/month.',
    100.00,
    0,
    30,
    30,
    NULL,
    TRUE,
    0
);

-- Scalability indexes for nearby worker discovery, job feeds, notifications, and billing
CREATE INDEX IF NOT EXISTS idx_tech_search
    ON technician_profiles (verification_status, is_available, featured_until, subscription_expires_at);
CREATE INDEX IF NOT EXISTS idx_req_discovery
    ON service_requests (status, end_date, latitude, longitude);
CREATE INDEX IF NOT EXISTS idx_req_customer
    ON service_requests (customer_id, created_at);
CREATE INDEX IF NOT EXISTS idx_quotes_req_tech
    ON quotes (request_id, technician_id);
CREATE INDEX IF NOT EXISTS idx_jobs_customer
    ON jobs (customer_id, status, created_at);
CREATE INDEX IF NOT EXISTS idx_jobs_tech
    ON jobs (technician_id, status, created_at);
CREATE INDEX IF NOT EXISTS idx_notif_user
    ON notifications (user_id, is_read, created_at);
CREATE INDEX IF NOT EXISTS idx_monetization_tx
    ON monetization_transactions (technician_id, status, created_at);
