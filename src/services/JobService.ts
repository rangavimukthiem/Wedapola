import pool from '../config/db';
import { notificationService } from './NotificationService';
import { storageService } from './storage/StorageService';
import { UploadedFile } from './storage/StorageProvider';
import { monetizationService } from './MonetizationService';

export class JobService {
    private async getCustomerProfileId(userId: number): Promise<number> {
        const [rows]: any = await pool.execute('SELECT id FROM customer_profiles WHERE user_id = ?', [userId]);
        if (rows.length > 0) return rows[0].id;

        const [res]: any = await pool.execute(
            'INSERT INTO customer_profiles (user_id, name) VALUES (?, ?)',
            [userId, 'Wedapola Customer']
        );
        return res.insertId;
    }

    private async getTechnicianProfileId(userId: number): Promise<number> {
        const [rows]: any = await pool.execute('SELECT id FROM technician_profiles WHERE user_id = ?', [userId]);
        if (rows.length === 0) throw new Error('Technician profile not found');
        return rows[0].id;
    }

    async createRequest(userId: number, data: any) {
        const [dateRows]: any = await pool.execute(
            `SELECT DATE(?) < CURRENT_DATE() AS start_date_passed,
                    DATE(?) < CURRENT_DATE() AS end_date_expired`,
            [data.startDate, data.endDate]
        );
        if (Number(dateRows[0].start_date_passed) === 1) {
            throw new Error('Job start date cannot be in the past');
        }
        if (Number(dateRows[0].end_date_expired) === 1) {
            throw new Error('Job end date has passed');
        }
        const customerId = await this.getCustomerProfileId(userId);
        const query = `
            INSERT INTO service_requests
            (customer_id, category_id, description, location_label, start_date, end_date, latitude, longitude, urgency, preferred_time, equipment_provided, near_hazard, target_technician_id)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `;
        const [result]: any = await pool.execute(query, [
            customerId,
            data.categoryId,
            data.description,
            data.locationLabel || null,
            data.startDate,
            data.endDate,
            data.latitude,
            data.longitude,
            data.urgency || 'MEDIUM',
            data.preferredTime || null,
            data.equipmentProvided ? 1 : 0,
            data.nearHazard ? 1 : 0,
            data.targetTechnicianId || null
        ]);

        const requestId = result.insertId;

        // Trigger async geo-dispatch notification to nearby verified workers
        await notificationService.notifyNearbyWorkers(
            requestId,
            data.categoryId,
            parseFloat(data.latitude),
            parseFloat(data.longitude),
            data.targetTechnicianId || null
        );

        return { id: requestId, ...data };
    }

    async getRequests(
        userId: number,
        role: string,
        location?: { latitude: number; longitude: number; radiusKm: number }
    ) {
        if (role === 'CUSTOMER') {
            const customerId = await this.getCustomerProfileId(userId);
            const [rows]: any = await pool.execute(
                `SELECT sr.*, sc.name_en AS category_name_en, sc.name_si AS category_name_si,
                        (sr.status IN ('REQUESTED', 'QUOTED')
                            AND sr.end_date IS NOT NULL
                            AND sr.end_date < CURRENT_DATE()) AS is_expired
                 FROM service_requests sr
                 JOIN service_categories sc ON sr.category_id = sc.id
                 WHERE sr.customer_id = ?
                 ORDER BY sr.created_at DESC`,
                [customerId]
            );
            return rows;
        } else if (role === 'TECHNICIAN') {
            if (!location) {
                throw new Error('Current GPS location is required to find nearby jobs');
            }
            const technicianId = await this.getTechnicianProfileId(userId);
            const [rows]: any = await pool.execute(
                `SELECT sr.*, sc.name_en AS category_name_en, sc.name_si AS category_name_si,
                        EXISTS(
                            SELECT 1 FROM quotes q
                            WHERE q.request_id = sr.id AND q.technician_id = ?
                        ) AS quote_submitted,
                        ROUND(
                            6371 * ACOS(LEAST(1.0, GREATEST(-1.0,
                                COS(RADIANS(?)) * COS(RADIANS(sr.latitude)) *
                                COS(RADIANS(sr.longitude) - RADIANS(?)) +
                                SIN(RADIANS(?)) * SIN(RADIANS(sr.latitude))
                            ))),
                            1
                        ) AS distance_km
                 FROM service_requests sr
                 JOIN service_categories sc ON sr.category_id = sc.id
                 WHERE sr.status IN ('REQUESTED', 'QUOTED')
                   AND sr.end_date >= CURRENT_DATE()
                   AND (sr.target_technician_id IS NULL OR sr.target_technician_id = ?)
                 HAVING distance_km <= ?
                 ORDER BY distance_km ASC, sr.created_at DESC
                 LIMIT 50`,
                [technicianId, location.latitude, location.longitude, location.latitude, technicianId, location.radiusKm]
            );
            return rows;
        }
        return [];
    }

    async getQuotes(userId: number, requestId: number) {
        const customerId = await this.getCustomerProfileId(userId);
        const [requests]: any = await pool.execute(
            'SELECT id FROM service_requests WHERE id = ? AND customer_id = ?',
            [requestId, customerId]
        );
        if (requests.length === 0) throw new Error('Request not found');

        const [quotes]: any = await pool.execute(
            `SELECT q.id, q.technician_id AS technicianId, tp.name AS technicianName,
                    tp.phone AS technicianPhone, tp.avatar_url AS technicianAvatarUrl,
                    tp.verification_status AS kycBadge, tp.rating,
                    tp.total_reviews AS totalReviews, tp.completed_jobs_count AS completedJobsCount,
                    (tp.featured_until IS NOT NULL AND tp.featured_until > NOW()) AS isFeatured,
                    (tp.subscription_expires_at IS NOT NULL AND tp.subscription_expires_at > NOW()) AS isSubscribed,
                    q.labor_cost AS laborCost, q.material_cost AS materialCost,
                    q.available_time AS availableTime, q.description AS notes
             FROM quotes q
             JOIN technician_profiles tp ON tp.id = q.technician_id
             WHERE q.request_id = ?
             ORDER BY isFeatured DESC, isSubscribed DESC,
                      (CASE tp.verification_status WHEN 'PRO' THEN 3 WHEN 'TRUSTED' THEN 2 ELSE 1 END) DESC,
                      tp.rating DESC, q.created_at DESC`,
            [requestId]
        );
        return quotes.map((q: any) => ({
            ...q,
            isFeatured: Boolean(Number(q.isFeatured)),
            isSubscribed: Boolean(Number(q.isSubscribed))
        }));
    }

    async submitQuote(userId: number, requestId: number, data: any) {
        const technicianId = await this.getTechnicianProfileId(userId);
        const laborCost = Number(data.laborCost);
        const materialCost = data.materialCost === undefined ? 0 : Number(data.materialCost);
        const total = laborCost + materialCost;
        if (!Number.isFinite(total)) throw new Error('Quote total is invalid');

        const connection = await pool.getConnection();
        let quoteId = 0;
        let creditUsage: any;

        try {
            await connection.beginTransaction();

            const [workerRows]: any = await connection.execute(
                'SELECT verification_status FROM technician_profiles WHERE id = ? FOR UPDATE',
                [technicianId]
            );
            if (!['BASIC_VERIFIED', 'TRUSTED', 'PRO'].includes(workerRows[0]?.verification_status)) {
                throw new Error('Worker KYC must be approved before submitting quotes');
            }
            const [requestRows]: any = await connection.execute(
                `SELECT id, status, target_technician_id,
                        (end_date IS NOT NULL AND end_date < CURRENT_DATE()) AS expired
                 FROM service_requests WHERE id = ? FOR UPDATE`,
                [requestId]
            );
            if (requestRows.length === 0) throw new Error('Request not found');
            if (Number(requestRows[0].expired) === 1 ||
                !['REQUESTED', 'QUOTED'].includes(requestRows[0].status)) {
                throw new Error('This request is no longer accepting quotes');
            }
            if (requestRows[0].target_technician_id &&
                requestRows[0].target_technician_id !== technicianId) {
                throw new Error('This request is no longer accepting quotes');
            }
            const [existingQuotes]: any = await connection.execute(
                'SELECT id FROM quotes WHERE request_id = ? AND technician_id = ? LIMIT 1',
                [requestId, technicianId]
            );
            if (existingQuotes.length > 0) {
                throw new Error('You have already submitted a quote for this request');
            }

            creditUsage = await monetizationService.consumeQuoteCredit(technicianId, requestId, connection);

            const query = `
                INSERT INTO quotes (request_id, technician_id, labor_cost, material_cost, total, description, estimated_duration_hours, available_time)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            `;

            const [result]: any = await connection.execute(query, [
                requestId,
                technicianId,
                laborCost,
                materialCost,
                total,
                typeof data.description === 'string' && data.description.trim()
                    ? data.description.trim()
                    : null,
                data.estimatedDurationHours || null,
                data.availableTime || null
            ]);
            quoteId = result.insertId;

            await connection.execute(
                'UPDATE service_requests SET status = "QUOTED" WHERE id = ? AND status = "REQUESTED"',
                [requestId]
            );

            await connection.commit();
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }

        // Notify customer
        const [reqRows]: any = await pool.execute(
            `SELECT cp.user_id FROM service_requests sr JOIN customer_profiles cp ON sr.customer_id = cp.id WHERE sr.id = ?`,
            [requestId]
        );
        if (reqRows.length > 0) {
            try {
                await notificationService.sendNotification(
                    reqRows[0].user_id,
                    'IN_APP',
                    'QUOTE_RECEIVED',
                    'New Quote Received',
                    `You received a quote of LKR ${total.toFixed(2)} for request #${requestId}.`
                );
            } catch (notificationError) {
                console.warn('Quote saved, but customer notification failed:', notificationError);
            }
        }

        return { id: quoteId, total, ...creditUsage };
    }

    async acceptQuote(userId: number, quoteId: number) {
        const customerId = await this.getCustomerProfileId(userId);
        const connection = await pool.getConnection();
        let requestId = 0;
        let technicianId = 0;
        let jobId = 0;
        const startPin = String(Math.floor(1000 + Math.random() * 9000));

        try {
            await connection.beginTransaction();
            const [quotes]: any = await connection.execute(
                'SELECT request_id, technician_id FROM quotes WHERE id = ? FOR UPDATE',
                [quoteId]
            );
            if (quotes.length === 0) throw new Error('Quote not found');
            requestId = Number(quotes[0].request_id);
            technicianId = Number(quotes[0].technician_id);

            const [requests]: any = await connection.execute(
                'SELECT id, status FROM service_requests WHERE id = ? AND customer_id = ? FOR UPDATE',
                [requestId, customerId]
            );
            if (requests.length === 0) throw new Error('Unauthorized');
            if (!['REQUESTED', 'QUOTED'].includes(requests[0].status)) {
                throw new Error('A worker has already been selected for this request');
            }

            await connection.execute('UPDATE quotes SET status = "ACCEPTED" WHERE id = ?', [quoteId]);
            await connection.execute('UPDATE quotes SET status = "REJECTED" WHERE request_id = ? AND id != ?', [requestId, quoteId]);

            const [result]: any = await connection.execute(
                'INSERT INTO jobs (request_id, quote_id, technician_id, customer_id, status, start_pin) VALUES (?, ?, ?, ?, ?, ?)',
                [requestId, quoteId, technicianId, customerId, 'ACCEPTED', startPin]
            );
            jobId = result.insertId;

            await connection.execute('UPDATE service_requests SET status = "ACCEPTED" WHERE id = ?', [requestId]);
            await connection.execute(
                'INSERT INTO job_status_history (job_id, status, notes, changed_by) VALUES (?, ?, ?, ?)',
                [jobId, 'ACCEPTED', 'Quote accepted by customer', userId]
            );

            await connection.commit();
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }

        const [techRows]: any = await pool.execute('SELECT user_id FROM technician_profiles WHERE id = ?', [technicianId]);
        if (techRows.length > 0) {
            try {
                await notificationService.sendNotification(
                    techRows[0].user_id,
                    'IN_APP',
                    'QUOTE_ACCEPTED',
                    'Quote Accepted!',
                    `Your quote for request #${requestId} was accepted. Job #${jobId} is now active.`
                );
            } catch (notifyErr) {
                console.warn('Quote accepted, but worker notification failed:', notifyErr);
            }
        }

        return { jobId, startPin };
    }

    async getJobs(userId: number, role: string) {
        if (role === 'CUSTOMER') {
            const customerId = await this.getCustomerProfileId(userId);
            const [rows]: any = await pool.execute(
                `SELECT j.*, tp.name AS technician_name, tp.phone AS technician_phone, q.total AS agreed_total,
                        EXISTS(SELECT 1 FROM reviews r WHERE r.job_id = j.id AND r.reviewer_role = 'CUSTOMER') AS client_reviewed,
                        EXISTS(SELECT 1 FROM reviews r WHERE r.job_id = j.id AND r.reviewer_role = 'TECHNICIAN') AS worker_reviewed
                 FROM jobs j
                 JOIN technician_profiles tp ON j.technician_id = tp.id
                 JOIN quotes q ON j.quote_id = q.id
                 WHERE j.customer_id = ?
                 ORDER BY j.created_at DESC`,
                [customerId]
            );
            return rows;
        } else if (role === 'TECHNICIAN') {
            const technicianId = await this.getTechnicianProfileId(userId);
            const [rows]: any = await pool.execute(
                `SELECT j.id, j.request_id, j.technician_id, j.customer_id, j.status,
                        j.created_at, j.updated_at, j.started_time, j.completed_time,
                        sr.description, sr.location_label, sr.start_date, sr.end_date,
                        sr.urgency, sr.latitude, sr.longitude,
                        sr.equipment_provided, sr.near_hazard,
                        sc.name_en AS category_name_en,
                        cp.name AS customer_name, cp.phone AS customer_phone,
                        q.total AS agreed_total,
                        (j.after_photo_key IS NOT NULL) AS after_photo_uploaded,
                        EXISTS(SELECT 1 FROM reviews r WHERE r.job_id = j.id AND r.reviewer_role = 'CUSTOMER') AS client_reviewed,
                        EXISTS(SELECT 1 FROM reviews r WHERE r.job_id = j.id AND r.reviewer_role = 'TECHNICIAN') AS worker_reviewed
                 FROM jobs j
                 JOIN customer_profiles cp ON j.customer_id = cp.id
                 JOIN quotes q ON j.quote_id = q.id
                 JOIN service_requests sr ON sr.id = j.request_id
                 JOIN service_categories sc ON sc.id = sr.category_id
                 WHERE j.technician_id = ?
                 ORDER BY j.created_at DESC`,
                [technicianId]
            );
            return rows;
        }
        return [];
    }

    async updateJobStatus(
        jobId: number,
        userId: number,
        role: string,
        status: string,
        options: { startPin?: string; notes?: string } = {}
    ) {
        const [jobs]: any = await pool.execute('SELECT * FROM jobs WHERE id = ?', [jobId]);
        if (jobs.length === 0) throw new Error('Job not found');
        const job = jobs[0];

        if (role === 'TECHNICIAN') {
            const techId = await this.getTechnicianProfileId(userId);
            if (job.technician_id !== techId) throw new Error('Unauthorized');
        } else if (role === 'CUSTOMER') {
            const custId = await this.getCustomerProfileId(userId);
            if (job.customer_id !== custId) throw new Error('Unauthorized');
        } else {
            throw new Error('Unauthorized');
        }

        const allowedNextStatuses: Record<string, Record<string, string[]>> = {
            TECHNICIAN: {
                ACCEPTED: ['TECHNICIAN_ON_THE_WAY'],
                TECHNICIAN_ON_THE_WAY: ['ARRIVED'],
                ARRIVED: ['IN_PROGRESS'],
                IN_PROGRESS: ['COMPLETED']
            },
            CUSTOMER: {
                COMPLETED: ['CUSTOMER_CONFIRMED']
            }
        };
        if (!allowedNextStatuses[role]?.[job.status]?.includes(status)) {
            throw new Error(`Cannot move a ${job.status} job to ${status}`);
        }

        if (status === 'IN_PROGRESS') {
            if (!/^\d{4}$/.test(options.startPin || '') || options.startPin !== job.start_pin) {
                throw new Error('Invalid start PIN provided by customer');
            }
            const [result]: any = await pool.execute(
                'UPDATE jobs SET status = ?, started_time = CURRENT_TIMESTAMP WHERE id = ? AND status = ?',
                [status, jobId, job.status]
            );
            if (result.affectedRows !== 1) throw new Error('Job status changed. Refresh and try again.');
        } else if (status === 'COMPLETED') {
            const [result]: any = await pool.execute(
                'UPDATE jobs SET status = ?, completed_time = CURRENT_TIMESTAMP WHERE id = ? AND status = ?',
                [status, jobId, job.status]
            );
            if (result.affectedRows !== 1) throw new Error('Job status changed. Refresh and try again.');
        } else {
            const [result]: any = await pool.execute(
                'UPDATE jobs SET status = ? WHERE id = ? AND status = ?',
                [status, jobId, job.status]
            );
            if (result.affectedRows !== 1) throw new Error('Job status changed. Refresh and try again.');
        }

        await pool.execute('UPDATE service_requests SET status = ? WHERE id = ?', [status, job.request_id]);
        await pool.execute(
            'INSERT INTO job_status_history (job_id, status, notes, changed_by) VALUES (?, ?, ?, ?)',
            [jobId, status, options.notes || null, userId]
        );

        try {
            const [partyRows]: any = await pool.execute(
                `SELECT cp.user_id AS customer_user_id, tp.user_id AS technician_user_id
                 FROM jobs j
                 JOIN customer_profiles cp ON j.customer_id = cp.id
                 JOIN technician_profiles tp ON j.technician_id = tp.id
                 WHERE j.id = ?`,
                [jobId]
            );
            if (partyRows.length > 0) {
                const { customer_user_id: customerUserId, technician_user_id: technicianUserId } = partyRows[0];
                const notificationMap: Record<string, { targetUserId: number; title: string; body: string }> = {
                    TECHNICIAN_ON_THE_WAY: {
                        targetUserId: customerUserId,
                        title: 'Worker On The Way',
                        body: `Your worker is on the way for Job #${jobId}.`
                    },
                    ARRIVED: {
                        targetUserId: customerUserId,
                        title: 'Worker Arrived',
                        body: `Your worker has arrived for Job #${jobId}. Share your 4-digit start PIN to begin.`
                    },
                    IN_PROGRESS: {
                        targetUserId: customerUserId,
                        title: 'Work Started',
                        body: `Work has started on Job #${jobId}.`
                    },
                    COMPLETED: {
                        targetUserId: customerUserId,
                        title: 'Job Completed',
                        body: `Job #${jobId} was marked completed. Please confirm payment and leave a rating.`
                    },
                    CUSTOMER_CONFIRMED: {
                        targetUserId: technicianUserId,
                        title: 'Payment Confirmed',
                        body: `The customer confirmed completion and payment for Job #${jobId}.`
                    }
                };
                const notif = notificationMap[status];
                if (notif) {
                    await notificationService.sendNotification(
                        notif.targetUserId,
                        'IN_APP',
                        `JOB_${status}`,
                        notif.title,
                        notif.body
                    );
                }
            }
        } catch (notificationError) {
            console.warn('Job status updated, but notification failed:', notificationError);
        }

        return { success: true, jobId, status };
    }

    async uploadJobPhoto(jobId: number, userId: number, photoType: 'before' | 'after', file: UploadedFile) {
        const [jobs]: any = await pool.execute('SELECT id FROM jobs WHERE id = ?', [jobId]);
        if (jobs.length === 0) throw new Error('Job not found');

        const result = await storageService.uploadFile(
            file,
            userId,
            `job_${photoType}_photo`,
            String(jobId),
            'PRIVATE'
        );

        const col = photoType === 'before' ? 'before_photo_key' : 'after_photo_key';
        await pool.execute(`UPDATE jobs SET ${col} = ? WHERE id = ?`, [result.storageKey, jobId]);

        return { success: true, photoType, storageKey: result.storageKey };
    }

    async submitReview(
        jobId: number,
        userId: number,
        role: 'CUSTOMER' | 'TECHNICIAN',
        data: { rating: number; behaviorTags?: string[]; comment?: string }
    ) {
        const [jobs]: any = await pool.execute(
            `SELECT j.*, cp.user_id AS customer_user_id, tp.user_id AS technician_user_id
             FROM jobs j
             JOIN customer_profiles cp ON j.customer_id = cp.id
             JOIN technician_profiles tp ON j.technician_id = tp.id
             WHERE j.id = ?`,
            [jobId]
        );
        if (jobs.length === 0) throw new Error('Job not found');
        const job = jobs[0];

        const isAuthorized = role === 'CUSTOMER'
            ? job.customer_user_id === userId
            : job.technician_user_id === userId;
        if (!isAuthorized) {
            throw new Error('Unauthorized');
        }
        if (!['COMPLETED', 'CUSTOMER_CONFIRMED', 'REVIEWED'].includes(job.status)) {
            throw new Error('Job must be completed before submitting a rating');
        }

        const [existingReviews]: any = await pool.execute(
            `SELECT id FROM reviews WHERE job_id = ? AND reviewer_role = ? LIMIT 1`,
            [jobId, role]
        );
        if (existingReviews.length > 0) {
            throw new Error('You have already submitted a rating for this job');
        }

        const targetUserId = role === 'CUSTOMER' ? job.technician_user_id : job.customer_user_id;
        // Hold 1-star or 2-star reviews in 24-hour admin quarantine queue
        const reviewStatus = data.rating <= 2 ? 'QUARANTINED' : 'PUBLISHED';

        const [result]: any = await pool.execute(
            `INSERT INTO reviews (job_id, reviewer_role, reviewer_id, target_id, rating, behavior_tags, comment, status)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
            [
                jobId,
                role,
                userId,
                targetUserId,
                data.rating,
                JSON.stringify(data.behaviorTags || []),
                data.comment || null,
                reviewStatus
            ]
        );

        if (role === 'CUSTOMER') {
            await pool.execute('UPDATE jobs SET status = "REVIEWED" WHERE id = ?', [jobId]);
            await pool.execute('UPDATE service_requests SET status = "REVIEWED" WHERE id = ?', [job.request_id]);

            if (reviewStatus === 'PUBLISHED') {
                await pool.execute(
                    `UPDATE technician_profiles tp
                     SET tp.rating = (SELECT COALESCE(AVG(r.rating), 0) FROM reviews r WHERE r.target_id = tp.user_id AND r.reviewer_role = 'CUSTOMER' AND r.status = 'PUBLISHED'),
                         tp.total_reviews = (SELECT COUNT(*) FROM reviews r WHERE r.target_id = tp.user_id AND r.reviewer_role = 'CUSTOMER' AND r.status = 'PUBLISHED'),
                         tp.completed_jobs_count = tp.completed_jobs_count + 1
                     WHERE tp.id = ?`,
                    [job.technician_id]
                );
            }
        } else if (role === 'TECHNICIAN' && reviewStatus === 'PUBLISHED') {
            await pool.execute(
                `UPDATE customer_profiles cp
                 SET cp.rating = (SELECT COALESCE(AVG(r.rating), 5.00) FROM reviews r WHERE r.target_id = cp.user_id AND r.reviewer_role = 'TECHNICIAN' AND r.status = 'PUBLISHED')
                 WHERE cp.id = ?`,
                [job.customer_id]
            );
        }

        return {
            reviewId: result.insertId,
            status: reviewStatus,
            quarantined: reviewStatus === 'QUARANTINED'
        };
    }
}

export const jobService = new JobService();
