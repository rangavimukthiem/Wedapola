import pool from '../config/db';
import { notificationService } from './NotificationService';

export const VERIFIED_WORKER_STATUSES = ['BASIC_VERIFIED', 'TRUSTED', 'PRO'] as const;

export type PlanType = 'CREDIT_BUNDLE' | 'VISIBILITY_BOOST' | 'SUBSCRIPTION';
export type PaymentMethod = 'LANKA_QR' | 'CARD' | 'BANK_TRANSFER';

export function getStarterCreditsAllowance(): number {
    const parsed = Number.parseInt(process.env.STARTER_QUOTE_CREDITS || '5', 10);
    return Number.isInteger(parsed) && parsed > 0 ? parsed : 5;
}

export class MonetizationService {
    async getPlans() {
        const [rows]: any = await pool.execute(
            `SELECT id, code, type, name_en, name_si, description_en,
                    price_lkr, credits_amount, boost_days, subscription_days,
                    monthly_quote_limit, priority_alerts, display_order
             FROM monetization_plans
             WHERE is_active = TRUE
             ORDER BY display_order ASC, id ASC`
        );
        return rows.map((row: any) => ({
            ...row,
            price_lkr: Number(row.price_lkr),
            priority_alerts: Boolean(row.priority_alerts)
        }));
    }

    async getWorkerWallet(userId: number) {
        const [rows]: any = await pool.execute(
            `SELECT tp.id AS technician_id, tp.verification_status, tp.quote_credits,
                    tp.starter_credits_granted, tp.featured_until,
                    tp.subscription_plan_code, tp.subscription_expires_at,
                    tp.subscription_quotes_remaining, tp.priority_alerts_until,
                    mp.name_en AS subscription_plan_name,
                    mp.monthly_quote_limit AS subscription_plan_limit,
                    (tp.featured_until IS NOT NULL AND tp.featured_until > NOW()) AS is_featured,
                    (tp.subscription_expires_at IS NOT NULL AND tp.subscription_expires_at > NOW()) AS has_active_subscription,
                    (tp.priority_alerts_until IS NOT NULL AND tp.priority_alerts_until > NOW()) AS has_priority_alerts
             FROM technician_profiles tp
             LEFT JOIN monetization_plans mp ON mp.code = tp.subscription_plan_code
             WHERE tp.user_id = ?
             LIMIT 1`,
            [userId]
        );
        if (rows.length === 0) {
            throw new Error('Technician profile not found');
        }
        const profile = rows[0];
        const [transactions]: any = await pool.execute(
            `SELECT mt.id, mt.plan_code, mt.transaction_type, mt.amount_lkr,
                    mt.credits_delta, mt.payment_method, mt.payment_reference,
                    mt.status, mt.notes, mt.created_at,
                    mp.name_en AS plan_name
             FROM monetization_transactions mt
             LEFT JOIN monetization_plans mp ON mp.code = mt.plan_code
             WHERE mt.technician_id = ?
             ORDER BY mt.created_at DESC, mt.id DESC
             LIMIT 25`,
            [profile.technician_id]
        );

        const hasActiveSubscription = Boolean(Number(profile.has_active_subscription));
        const subscriptionQuotesRemaining = profile.subscription_quotes_remaining === null
            ? null
            : Number(profile.subscription_quotes_remaining);

        return {
            technicianId: Number(profile.technician_id),
            verificationStatus: profile.verification_status,
            isVerified: VERIFIED_WORKER_STATUSES.includes(profile.verification_status),
            starterCreditsAllowance: getStarterCreditsAllowance(),
            starterCreditsGranted: Boolean(profile.starter_credits_granted),
            quoteCredits: Number(profile.quote_credits || 0),
            isFeatured: Boolean(Number(profile.is_featured)),
            featuredUntil: profile.featured_until,
            hasActiveSubscription,
            subscriptionPlanCode: hasActiveSubscription ? profile.subscription_plan_code : null,
            subscriptionPlanName: hasActiveSubscription ? (profile.subscription_plan_name || profile.subscription_plan_code) : null,
            subscriptionExpiresAt: profile.subscription_expires_at,
            subscriptionQuotesRemaining: hasActiveSubscription ? subscriptionQuotesRemaining : null,
            isUnlimitedSubscription: hasActiveSubscription && profile.subscription_plan_limit === null,
            hasPriorityAlerts: Boolean(Number(profile.has_priority_alerts)),
            priorityAlertsUntil: profile.priority_alerts_until,
            transactions: transactions.map((tx: any) => ({
                ...tx,
                amount_lkr: Number(tx.amount_lkr || 0),
                credits_delta: Number(tx.credits_delta || 0)
            }))
        };
    }

    async grantStarterCreditsIfEligible(
        technicianId: number,
        existingConnection?: any
    ): Promise<{ granted: boolean; creditsAdded: number; userId?: number }> {
        const ownConnection = !existingConnection;
        const connection = existingConnection || (await pool.getConnection());
        let userId: number | undefined;
        let granted = false;
        const starterCredits = getStarterCreditsAllowance();

        try {
            if (ownConnection) {
                await connection.beginTransaction();
            }

            const [rows]: any = await connection.execute(
                `SELECT id, user_id, verification_status, starter_credits_granted
                 FROM technician_profiles
                 WHERE id = ?
                 FOR UPDATE`,
                [technicianId]
            );
            if (rows.length === 0) {
                if (ownConnection) await connection.commit();
                return { granted: false, creditsAdded: 0 };
            }

            const worker = rows[0];
            userId = Number(worker.user_id);
            const isVerified = VERIFIED_WORKER_STATUSES.includes(worker.verification_status);
            const alreadyGranted = Boolean(worker.starter_credits_granted);

            if (isVerified && !alreadyGranted) {
                await connection.execute(
                    `UPDATE technician_profiles
                     SET quote_credits = quote_credits + ?,
                         starter_credits_granted = TRUE
                     WHERE id = ?`,
                    [starterCredits, technicianId]
                );
                await connection.execute(
                    `INSERT INTO monetization_transactions
                     (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, status, notes)
                     VALUES (?, NULL, 'STARTER_GRANT', 0.00, ?, 'FREE', 'COMPLETED', ?)`,
                    [
                        technicianId,
                        starterCredits,
                        `Starter allowance of ${starterCredits} free quote credits upon KYC approval`
                    ]
                );
                granted = true;
            }

            if (ownConnection) {
                await connection.commit();
            }
        } catch (error) {
            if (ownConnection) {
                await connection.rollback();
            }
            throw error;
        } finally {
            if (ownConnection) {
                connection.release();
            }
        }

        if (granted && userId) {
            try {
                await notificationService.sendNotification(
                    userId,
                    'IN_APP',
                    'STARTER_CREDITS_GRANTED',
                    'KYC Approved! Free Quote Credits Added',
                    `You received ${starterCredits} free starter quote credits to bid on nearby jobs.`
                );
            } catch (notifyErr) {
                console.warn('Starter credit granted, notification failed:', notifyErr);
            }
        }

        return { granted, creditsAdded: granted ? starterCredits : 0, userId };
    }

    async consumeQuoteCredit(technicianId: number, requestId: number, connection: any) {
        const [rows]: any = await connection.execute(
            `SELECT tp.quote_credits, tp.subscription_plan_code, tp.subscription_expires_at,
                    tp.subscription_quotes_remaining, mp.monthly_quote_limit,
                    (tp.subscription_expires_at IS NOT NULL AND tp.subscription_expires_at > NOW()) AS has_active_subscription
             FROM technician_profiles tp
             LEFT JOIN monetization_plans mp ON mp.code = tp.subscription_plan_code
             WHERE tp.id = ?
             FOR UPDATE`,
            [technicianId]
        );
        if (rows.length === 0) {
            throw new Error('Technician profile not found');
        }

        const profile = rows[0];
        const hasActiveSubscription = Boolean(Number(profile.has_active_subscription));
        const currentCredits = Number(profile.quote_credits || 0);

        if (hasActiveSubscription) {
            const isUnlimited = profile.subscription_plan_code &&
                profile.monthly_quote_limit === null &&
                profile.subscription_quotes_remaining === null;
            if (isUnlimited) {
                await connection.execute(
                    `INSERT INTO monetization_transactions
                     (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, status, notes)
                     VALUES (?, ?, 'QUOTE_DEDUCTION', 0.00, 0, 'WALLET', 'COMPLETED', ?)`,
                    [
                        technicianId,
                        profile.subscription_plan_code,
                        `Unlimited subscription quote used for request #${requestId}`
                    ]
                );
                return {
                    source: 'SUBSCRIPTION_UNLIMITED',
                    quoteCreditsRemaining: currentCredits,
                    subscriptionQuotesRemaining: null
                };
            }

            const subRemaining = Number(profile.subscription_quotes_remaining || 0);
            if (subRemaining > 0) {
                const nextSubRemaining = subRemaining - 1;
                await connection.execute(
                    `UPDATE technician_profiles
                     SET subscription_quotes_remaining = ?
                     WHERE id = ?`,
                    [nextSubRemaining, technicianId]
                );
                await connection.execute(
                    `INSERT INTO monetization_transactions
                     (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, status, notes)
                     VALUES (?, ?, 'QUOTE_DEDUCTION', 0.00, 0, 'WALLET', 'COMPLETED', ?)`,
                    [
                        technicianId,
                        profile.subscription_plan_code,
                        `Monthly subscription quota used for request #${requestId}`
                    ]
                );
                return {
                    source: 'SUBSCRIPTION_QUOTA',
                    quoteCreditsRemaining: currentCredits,
                    subscriptionQuotesRemaining: nextSubRemaining
                };
            }
        }

        if (currentCredits <= 0) {
            throw new Error('Insufficient quote credits. Purchase a credit bundle or monthly plan to submit more quotes.');
        }

        const nextCredits = currentCredits - 1;
        await connection.execute(
            `UPDATE technician_profiles SET quote_credits = ? WHERE id = ?`,
            [nextCredits, technicianId]
        );
        await connection.execute(
            `INSERT INTO monetization_transactions
             (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, status, notes)
             VALUES (?, NULL, 'QUOTE_DEDUCTION', 0.00, -1, 'WALLET', 'COMPLETED', ?)`,
            [technicianId, `1 quote credit used for request #${requestId}`]
        );

        return {
            source: 'CREDIT_WALLET',
            quoteCreditsRemaining: nextCredits,
            subscriptionQuotesRemaining: hasActiveSubscription ? 0 : null
        };
    }

    async purchasePlan(
        userId: number,
        planCode: string,
        paymentMethod: PaymentMethod,
        paymentReference?: string
    ) {
        const normalizedRef = typeof paymentReference === 'string' ? paymentReference.trim() : '';
        if (paymentMethod === 'BANK_TRANSFER' && !normalizedRef) {
            throw new Error('Payment reference is required for bank transfer orders');
        }

        const autoActivate =
            paymentMethod !== 'BANK_TRANSFER' &&
            process.env.MONETIZATION_AUTO_ACTIVATE !== 'false';
        const txStatus = autoActivate ? 'COMPLETED' : 'PENDING';

        const connection = await pool.getConnection();
        let txId = 0;
        let plan: any;
        let technicianId = 0;

        try {
            await connection.beginTransaction();

            const [planRows]: any = await connection.execute(
                `SELECT * FROM monetization_plans WHERE code = ? AND is_active = TRUE LIMIT 1`,
                [planCode]
            );
            if (planRows.length === 0) {
                throw new Error('Selected plan was not found');
            }
            plan = planRows[0];

            const [workerRows]: any = await connection.execute(
                `SELECT id, user_id, verification_status
                 FROM technician_profiles
                 WHERE user_id = ?
                 FOR UPDATE`,
                [userId]
            );
            if (workerRows.length === 0) {
                throw new Error('Technician profile not found');
            }

            const worker = workerRows[0];
            technicianId = Number(worker.id);
            if (!VERIFIED_WORKER_STATUSES.includes(worker.verification_status)) {
                throw new Error('Complete worker KYC approval before purchasing credits, boosts, or plans');
            }

            const transactionType =
                plan.type === 'CREDIT_BUNDLE'
                    ? 'CREDIT_PURCHASE'
                    : plan.type === 'VISIBILITY_BOOST'
                    ? 'BOOST_PURCHASE'
                    : 'SUBSCRIPTION_PURCHASE';

            const [txResult]: any = await connection.execute(
                `INSERT INTO monetization_transactions
                 (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, payment_reference, status, notes)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
                [
                    technicianId,
                    plan.code,
                    transactionType,
                    plan.price_lkr,
                    plan.type === 'CREDIT_BUNDLE' ? plan.credits_amount : 0,
                    paymentMethod,
                    normalizedRef || null,
                    txStatus,
                    autoActivate
                        ? `Activated ${plan.name_en} via ${paymentMethod}`
                        : `Awaiting payment verification for ${plan.name_en}`
                ]
            );
            txId = txResult.insertId;

            if (autoActivate) {
                await this.applyPlanEntitlements(connection, technicianId, plan);
            }

            await connection.commit();
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }

        if (autoActivate) {
            try {
                await notificationService.sendNotification(
                    userId,
                    'IN_APP',
                    'MONETIZATION_ACTIVATED',
                    `${plan.name_en} Activated`,
                    `Your ${plan.name_en} (LKR ${Number(plan.price_lkr).toFixed(0)}) is now active on your worker account.`
                );
            } catch (notifyErr) {
                console.warn('Plan activated, notification failed:', notifyErr);
            }
        }

        const wallet = await this.getWorkerWallet(userId);
        return {
            transactionId: txId,
            status: txStatus,
            planCode: plan.code,
            wallet
        };
    }

    private async applyPlanEntitlements(connection: any, technicianId: number, plan: any) {
        if (plan.type === 'CREDIT_BUNDLE') {
            await connection.execute(
                `UPDATE technician_profiles
                 SET quote_credits = quote_credits + ?
                 WHERE id = ?`,
                [Number(plan.credits_amount || 0), technicianId]
            );
            return;
        }

        if (plan.type === 'VISIBILITY_BOOST') {
            const boostDays = Math.max(1, Number(plan.boost_days || 7));
            await connection.execute(
                `UPDATE technician_profiles
                 SET featured_until = DATE_ADD(GREATEST(NOW(), COALESCE(featured_until, NOW())), INTERVAL ? DAY)
                 WHERE id = ?`,
                [boostDays, technicianId]
            );
            return;
        }

        if (plan.type === 'SUBSCRIPTION') {
            const subDays = Math.max(1, Number(plan.subscription_days || 30));
            const boostDays = Math.max(0, Number(plan.boost_days || 0));
            const monthlyLimit = plan.monthly_quote_limit === null
                ? null
                : Number(plan.monthly_quote_limit);

            await connection.execute(
                `UPDATE technician_profiles
                 SET subscription_plan_code = ?,
                     subscription_expires_at = DATE_ADD(GREATEST(NOW(), COALESCE(subscription_expires_at, NOW())), INTERVAL ? DAY),
                     subscription_quotes_remaining = ?,
                     priority_alerts_until = CASE
                         WHEN ? = 1 THEN DATE_ADD(GREATEST(NOW(), COALESCE(priority_alerts_until, NOW())), INTERVAL ? DAY)
                         ELSE priority_alerts_until
                     END,
                     featured_until = CASE
                         WHEN ? > 0 THEN DATE_ADD(GREATEST(NOW(), COALESCE(featured_until, NOW())), INTERVAL ? DAY)
                         ELSE featured_until
                     END
                 WHERE id = ?`,
                [
                    plan.code,
                    subDays,
                    monthlyLimit,
                    plan.priority_alerts ? 1 : 0,
                    subDays,
                    boostDays,
                    boostDays,
                    technicianId
                ]
            );
        }
    }

    async getAdminMonetizationOverview() {
        const [summaryRows]: any = await pool.execute(`
            SELECT
                COALESCE(SUM(CASE WHEN status = 'COMPLETED' THEN amount_lkr ELSE 0 END), 0) AS total_revenue_lkr,
                SUM(CASE WHEN status = 'PENDING' THEN 1 ELSE 0 END) AS pending_orders,
                SUM(CASE WHEN status = 'COMPLETED' AND transaction_type = 'CREDIT_PURCHASE' THEN 1 ELSE 0 END) AS credit_orders,
                SUM(CASE WHEN status = 'COMPLETED' AND transaction_type = 'BOOST_PURCHASE' THEN 1 ELSE 0 END) AS boost_orders,
                SUM(CASE WHEN status = 'COMPLETED' AND transaction_type = 'SUBSCRIPTION_PURCHASE' THEN 1 ELSE 0 END) AS subscription_orders
            FROM monetization_transactions
        `);
        const [workerSummary]: any = await pool.execute(`
            SELECT
                SUM(CASE WHEN featured_until IS NOT NULL AND featured_until > NOW() THEN 1 ELSE 0 END) AS active_boosted_workers,
                SUM(CASE WHEN subscription_expires_at IS NOT NULL AND subscription_expires_at > NOW() THEN 1 ELSE 0 END) AS active_subscribers
            FROM technician_profiles
        `);
        const [transactions]: any = await pool.execute(`
            SELECT mt.*, tp.name AS technician_name, tp.phone AS technician_phone,
                   tp.verification_status, mp.name_en AS plan_name
            FROM monetization_transactions mt
            JOIN technician_profiles tp ON tp.id = mt.technician_id
            LEFT JOIN monetization_plans mp ON mp.code = mt.plan_code
            ORDER BY (mt.status = 'PENDING') DESC, mt.created_at DESC, mt.id DESC
            LIMIT 100
        `);

        return {
            summary: {
                totalRevenueLkr: Number(summaryRows[0]?.total_revenue_lkr || 0),
                pendingOrders: Number(summaryRows[0]?.pending_orders || 0),
                creditOrders: Number(summaryRows[0]?.credit_orders || 0),
                boostOrders: Number(summaryRows[0]?.boost_orders || 0),
                subscriptionOrders: Number(summaryRows[0]?.subscription_orders || 0),
                activeBoostedWorkers: Number(workerSummary[0]?.active_boosted_workers || 0),
                activeSubscribers: Number(workerSummary[0]?.active_subscribers || 0)
            },
            transactions
        };
    }

    async reviewTransaction(txId: number, decision: 'approve' | 'reject', note?: string) {
        const connection = await pool.getConnection();
        let targetUserId = 0;
        let planName = 'Monetization order';
        const finalStatus = decision === 'approve' ? 'COMPLETED' : 'REJECTED';

        try {
            await connection.beginTransaction();
            const [txRows]: any = await connection.execute(
                `SELECT mt.*, tp.user_id
                 FROM monetization_transactions mt
                 JOIN technician_profiles tp ON tp.id = mt.technician_id
                 WHERE mt.id = ?
                 FOR UPDATE`,
                [txId]
            );
            if (txRows.length === 0) {
                throw new Error('Transaction not found');
            }
            const tx = txRows[0];
            if (tx.status !== 'PENDING') {
                throw new Error('Only pending transactions can be reviewed');
            }
            targetUserId = Number(tx.user_id);

            if (decision === 'approve' && tx.plan_code) {
                const [planRows]: any = await connection.execute(
                    `SELECT * FROM monetization_plans WHERE code = ? LIMIT 1`,
                    [tx.plan_code]
                );
                if (planRows.length === 0) {
                    throw new Error('Associated plan not found');
                }
                planName = planRows[0].name_en;
                await this.applyPlanEntitlements(connection, Number(tx.technician_id), planRows[0]);
            }

            await connection.execute(
                `UPDATE monetization_transactions
                 SET status = ?, notes = COALESCE(NULLIF(?, ''), notes)
                 WHERE id = ?`,
                [finalStatus, note?.trim() || '', txId]
            );

            await connection.commit();
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }

        if (targetUserId > 0) {
            try {
                await notificationService.sendNotification(
                    targetUserId,
                    'IN_APP',
                    'MONETIZATION_REVIEWED',
                    decision === 'approve' ? `${planName} Approved` : `${planName} Rejected`,
                    decision === 'approve'
                        ? `Your payment was verified and ${planName} is now active.`
                        : `Your payment order could not be verified${note ? `: ${note}` : '.'}`
                );
            } catch (notifyErr) {
                console.warn('Transaction reviewed, notification failed:', notifyErr);
            }
        }

        return { success: true, status: finalStatus };
    }

    async adjustWorkerCredits(technicianId: number, creditsDelta: number, note: string) {
        const connection = await pool.getConnection();
        let targetUserId = 0;

        try {
            await connection.beginTransaction();
            const [rows]: any = await connection.execute(
                `SELECT id, user_id, quote_credits FROM technician_profiles WHERE id = ? FOR UPDATE`,
                [technicianId]
            );
            if (rows.length === 0) {
                throw new Error('Technician profile not found');
            }
            targetUserId = Number(rows[0].user_id);
            const nextCredits = Math.max(0, Number(rows[0].quote_credits || 0) + creditsDelta);

            await connection.execute(
                `UPDATE technician_profiles SET quote_credits = ? WHERE id = ?`,
                [nextCredits, technicianId]
            );
            await connection.execute(
                `INSERT INTO monetization_transactions
                 (technician_id, plan_code, transaction_type, amount_lkr, credits_delta, payment_method, status, notes)
                 VALUES (?, NULL, 'ADMIN_ADJUSTMENT', 0.00, ?, 'FREE', 'COMPLETED', ?)`,
                [technicianId, creditsDelta, note.trim() || 'Admin credit adjustment']
            );
            await connection.commit();
            return { success: true, quoteCredits: nextCredits };
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }
}

export const monetizationService = new MonetizationService();
