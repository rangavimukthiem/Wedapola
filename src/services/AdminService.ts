import pool from '../config/db';
import jwt from 'jsonwebtoken';
import { storageService } from './storage/StorageService';
import { monetizationService } from './MonetizationService';

export class AdminService {
    async authenticate(username: string, pass: string) {
        const expectedUser = process.env.ADMIN_USER || 'admin';
        const expectedPass = process.env.ADMIN_PASS || 'admin123';

        // Check if matches admin env credentials
        if (username === expectedUser && pass === expectedPass) {
            const token = jwt.sign(
                { userId: 1, username: 'admin', role: 'ADMIN' },
                process.env.JWT_SECRET || 'dev_jwt_secret',
                { expiresIn: '7d' }
            );
            return {
                token,
                user: { id: 1, username: 'admin', role: 'ADMIN', name: 'Wedapola System Admin' }
            };
        }

        // Check against users table if credentials match
        try {
            const [users]: any = await pool.execute(
                `SELECT id, email, role FROM users WHERE (email = ? OR phone = ?) AND role = 'ADMIN' LIMIT 1`,
                [username, username]
            );
            if (users && users.length > 0 && pass === expectedPass) {
                const user = users[0];
                const token = jwt.sign(
                    { userId: user.id, username: user.email, role: 'ADMIN' },
                    process.env.JWT_SECRET || 'dev_jwt_secret',
                    { expiresIn: '7d' }
                );
                return {
                    token,
                    user: { id: user.id, username: user.email, role: 'ADMIN', name: 'Wedapola Admin' }
                };
            }
        } catch (err) {
            console.warn('DB check note in admin auth:', err);
        }

        throw new Error('Invalid username or password');
    }

    async getStats() {
        const [techStats]: any = await pool.execute(`
            SELECT
                COUNT(*) as total,
                SUM(CASE WHEN verification_status = 'PENDING' THEN 1 ELSE 0 END) as pending,
                SUM(CASE WHEN verification_status = 'BASIC_VERIFIED' THEN 1 ELSE 0 END) as basic,
                SUM(CASE WHEN verification_status = 'TRUSTED' THEN 1 ELSE 0 END) as trusted,
                SUM(CASE WHEN verification_status = 'PRO' THEN 1 ELSE 0 END) as pro,
                SUM(CASE WHEN is_available = TRUE THEN 1 ELSE 0 END) as available
            FROM technician_profiles
        `);

        const [catStats]: any = await pool.execute(`SELECT COUNT(*) as total FROM service_categories`);
        const [inquiries]: any = await pool.execute(`SELECT COUNT(*) as total FROM customer_inquiries`);

        return {
            totalWorkers: techStats[0]?.total || 0,
            pendingKyc: techStats[0]?.pending || 0,
            basicVerified: techStats[0]?.basic || 0,
            trusted: techStats[0]?.trusted || 0,
            pro: techStats[0]?.pro || 0,
            availableWorkers: techStats[0]?.available || 0,
            totalCategories: catStats[0]?.total || 0,
            totalInquiries: inquiries[0]?.total || 0
        };
    }

    async getJobs(status?: string, search?: string) {
        const conditions: string[] = [];
        const params: any[] = [];
        const allowedStatuses = [
            'ACCEPTED', 'TECHNICIAN_ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS',
            'COMPLETED', 'CUSTOMER_CONFIRMED', 'REVIEWED', 'CANCELLED', 'DISPUTED'
        ];

        if (status && status !== 'ALL' && allowedStatuses.includes(status)) {
            conditions.push('j.status = ?');
            params.push(status);
        }
        if (search?.trim()) {
            const term = `%${search.trim()}%`;
            conditions.push(`(
                CAST(j.id AS CHAR) LIKE ? OR CAST(j.request_id AS CHAR) LIKE ? OR
                sr.description LIKE ? OR sr.location_label LIKE ? OR sc.name_en LIKE ? OR
                cp.name LIKE ? OR tp.name LIKE ?
            )`);
            params.push(term, term, term, term, term, term, term);
        }

        const where = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';
        const [rows]: any = await pool.execute(`
            SELECT
                j.id, j.request_id, j.status, j.created_at, j.updated_at,
                sr.description, sr.location_label, sr.start_date, sr.urgency,
                sc.name_en AS category_name,
                cp.name AS customer_name,
                tp.name AS technician_name,
                q.total AS agreed_total
            FROM jobs j
            JOIN service_requests sr ON sr.id = j.request_id
            JOIN service_categories sc ON sc.id = sr.category_id
            LEFT JOIN customer_profiles cp ON cp.id = j.customer_id
            LEFT JOIN technician_profiles tp ON tp.id = j.technician_id
            LEFT JOIN quotes q ON q.id = j.quote_id
            ${where}
            ORDER BY j.created_at DESC
            LIMIT 100
        `, params);
        return rows;
    }

    async getTechnicians(status?: string, search?: string) {
        let whereClause = "1=1";
        const params: any[] = [];

        if (status && status !== 'ALL') {
            whereClause += " AND t.verification_status = ?";
            params.push(status);
        }

        if (search && search.trim() !== '') {
            whereClause += " AND (t.name LIKE ? OR t.phone LIKE ? OR t.nic_number LIKE ?)";
            const p = `%${search.trim()}%`;
            params.push(p, p, p);
        }

        const query = `
            SELECT
                t.id, t.user_id, t.name, t.phone, t.nic_number, t.bio, t.verification_status,
                t.police_report_status, t.rating, t.total_reviews, t.completed_jobs_count,
                t.is_available, t.created_at, t.latitude, t.longitude,
                COALESCE(GROUP_CONCAT(sc.name_en SEPARATOR ', '), 'General Handyman') AS categories
            FROM technician_profiles t
            LEFT JOIN technician_services ts ON t.id = ts.technician_id
            LEFT JOIN service_categories sc ON ts.category_id = sc.id
            WHERE ${whereClause}
            GROUP BY t.id
            ORDER BY t.created_at DESC
        `;

        const [rows]: any = await pool.execute(query, params);
        return rows;
    }

    async getKycQueue() {
        const [rows]: any = await pool.execute(`
            SELECT t.id, t.name, t.phone, t.nic_number, t.bio, t.qualifications,
                   t.reference_links, t.created_at, t.kyc_submitted_at,
                   t.nic_front_key IS NOT NULL AS has_nic_front,
                   t.nic_back_key IS NOT NULL AS has_nic_back,
                   t.selfie_key IS NOT NULL AS has_selfie,
                   COALESCE((
                       SELECT GROUP_CONCAT(sc.name_en SEPARATOR ', ')
                       FROM technician_services ts
                       JOIN service_categories sc ON sc.id = ts.category_id
                       WHERE ts.technician_id = t.id
                   ), '') AS categories
            FROM technician_profiles t
            WHERE t.verification_status = 'PENDING' AND t.kyc_submitted_at IS NOT NULL
            ORDER BY t.kyc_submitted_at ASC
        `);
        return rows;
    }

    async getKycDocument(technicianId: number, docType: string) {
        const columns: Record<string, string> = {
            nic_front: 'nic_front_key',
            nic_back: 'nic_back_key',
            selfie: 'selfie_key',
            address_proof: 'address_proof_key',
            nvq_cert: 'nvq_cert_key',
            police_report: 'police_report_key'
        };
        const column = columns[docType];
        if (!column) throw new Error('Unsupported KYC document type');

        const [rows]: any = await pool.execute(
            `SELECT sf.storage_key, sf.storage_provider, sf.storage_bucket, sf.mime_type
             FROM technician_profiles t
             JOIN storage_files sf
               ON sf.storage_key = t.${column}
              AND sf.owner_id = t.user_id
              AND sf.entity_type = ?
              AND sf.visibility = 'PRIVATE'
             WHERE t.id = ?`,
            [`kyc_${docType}`, technicianId]
        );
        if (rows.length === 0) throw new Error('KYC document not found');

        const document = rows[0];
        return {
            buffer: await storageService.readPrivateFile(
                document.storage_key,
                document.storage_provider,
                document.storage_bucket
            ),
            mimeType: document.mime_type || 'application/octet-stream'
        };
    }

    async reviewKyc(technicianId: number, decision: 'approve' | 'reject', reason?: string) {
        const [rows]: any = await pool.execute(
            `SELECT id, user_id, nic_front_key, nic_back_key, selfie_key, kyc_submitted_at,
                    (SELECT COUNT(*) FROM technician_services WHERE technician_id = technician_profiles.id) AS skill_count
             FROM technician_profiles
             WHERE id = ? AND verification_status = 'PENDING'`,
            [technicianId]
        );
        if (rows.length === 0 || !rows[0].kyc_submitted_at) {
            throw new Error('KYC application is not pending review');
        }

        if (decision === 'approve' && (
            !rows[0].nic_front_key || !rows[0].nic_back_key || !rows[0].selfie_key || rows[0].skill_count < 1
        )) {
            throw new Error('Required NIC, selfie, and worker skill details must be submitted');
        }
        if (decision === 'approve') {
            const [documents]: any = await pool.execute(
                `SELECT COUNT(DISTINCT storage_key) AS count
                 FROM storage_files
                 WHERE owner_id = ? AND visibility = 'PRIVATE'
                   AND (
                       (storage_key = ? AND entity_type = 'kyc_nic_front') OR
                       (storage_key = ? AND entity_type = 'kyc_nic_back') OR
                       (storage_key = ? AND entity_type = 'kyc_selfie')
                   )`,
                [rows[0].user_id, rows[0].nic_front_key, rows[0].nic_back_key, rows[0].selfie_key]
            );
            if (documents[0].count !== 3) {
                throw new Error('One or more identity documents are unavailable');
            }
        }
        if (decision === 'reject' && !reason?.trim()) {
            throw new Error('A rejection reason is required');
        }

        const status = decision === 'approve' ? 'BASIC_VERIFIED' : 'REJECTED';
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();
            const [result]: any = await connection.execute(
                `UPDATE technician_profiles
                 SET verification_status = ?, kyc_rejection_reason = ?, updated_at = CURRENT_TIMESTAMP
                 WHERE id = ? AND verification_status = 'PENDING' AND kyc_submitted_at IS NOT NULL`,
                [status, decision === 'reject' ? reason!.trim() : null, technicianId]
            );
            if (result.affectedRows !== 1) throw new Error('KYC application has already been reviewed');
            let starterCredits = 0;
            if (decision === 'approve') {
                const grant = await monetizationService.grantStarterCreditsIfEligible(technicianId, connection);
                starterCredits = grant.creditsAdded;
            }
            await connection.commit();
            return { success: true, status, starterCreditsAdded: starterCredits };
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }

    async updateTechnicianStatus(id: number, status: string) {
        const allowedStatuses = ['PENDING', 'BASIC_VERIFIED', 'TRUSTED', 'PRO', 'REJECTED', 'SUSPENDED'];
        if (!allowedStatuses.includes(status)) {
            throw new Error('Invalid worker verification status');
        }
        if (['BASIC_VERIFIED', 'TRUSTED', 'PRO'].includes(status)) {
            const [rows]: any = await pool.execute(
                `SELECT user_id, kyc_submitted_at, nic_front_key, nic_back_key, selfie_key,
                        (SELECT COUNT(*) FROM technician_services WHERE technician_id = technician_profiles.id) AS skill_count
                 FROM technician_profiles WHERE id = ?`,
                [id]
            );
            if (rows.length === 0 || !rows[0].kyc_submitted_at || !rows[0].nic_front_key || !rows[0].nic_back_key || !rows[0].selfie_key || rows[0].skill_count < 1) {
                throw new Error('Worker must submit complete KYC documents before approval');
            }
            const [documents]: any = await pool.execute(
                `SELECT COUNT(DISTINCT storage_key) AS count FROM storage_files
                 WHERE owner_id = ? AND visibility = 'PRIVATE' AND (
                     (storage_key = ? AND entity_type = 'kyc_nic_front') OR
                     (storage_key = ? AND entity_type = 'kyc_nic_back') OR
                     (storage_key = ? AND entity_type = 'kyc_selfie')
                 )`,
                [rows[0].user_id, rows[0].nic_front_key, rows[0].nic_back_key, rows[0].selfie_key]
            );
            if (documents[0].count !== 3) {
                throw new Error('Worker identity documents are unavailable');
            }
        }
        const [existing]: any = await pool.execute(
            'SELECT id FROM technician_profiles WHERE id = ?',
            [id]
        );
        if (existing.length === 0) throw new Error('Worker profile not found');
        await pool.execute(
            `UPDATE technician_profiles SET verification_status = ?, updated_at = CURRENT_TIMESTAMP WHERE id = ?`,
            [status, id]
        );
        let starterCreditsAdded = 0;
        if (['BASIC_VERIFIED', 'TRUSTED', 'PRO'].includes(status)) {
            const grant = await monetizationService.grantStarterCreditsIfEligible(id);
            starterCreditsAdded = grant.creditsAdded;
        }
        return { success: true, message: `Technician status updated to ${status}`, starterCreditsAdded };
    }

    async createTechnician(data: {
        name: string;
        phone: string;
        nicNumber?: string;
        bio?: string;
        categoryId?: number;
        latitude?: number;
        longitude?: number;
    }) {
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();
            const googleId = 'manual_' + Date.now();
            const email = `tech_${Date.now()}@wedapola.local`;
            
            const [userResult]: any = await connection.execute(
                `INSERT INTO users (google_user_id, email, phone, role) VALUES (?, ?, ?, 'USER')`,
                [googleId, email, data.phone]
            );
            const userId = userResult.insertId;

            await connection.execute(
                `INSERT INTO customer_profiles (user_id, name, phone) VALUES (?, ?, ?)`,
                [userId, data.name, data.phone]
            );

            const [techResult]: any = await connection.execute(
                `INSERT INTO technician_profiles (user_id, name, phone, nic_number, bio, verification_status, latitude, longitude)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
                [
                    userId,
                    data.name,
                    data.phone,
                    data.nicNumber || null,
                    data.bio || 'General handyman and technical services.',
                    'PENDING',
                    data.latitude || 6.9271,
                    data.longitude || 79.8612
                ]
            );
            const techId = techResult.insertId;

            if (data.categoryId) {
                await connection.execute(
                    `INSERT IGNORE INTO technician_services (technician_id, category_id) VALUES (?, ?)`,
                    [techId, data.categoryId]
                );
            }

            await connection.commit();
            return { success: true, id: techId, message: 'Technician registered successfully' };
        } catch (error) {
            try {
                await connection.rollback();
            } catch (rollbackError) {
                console.error('Failed to roll back technician creation:', rollbackError);
            }
            throw error;
        } finally {
            connection.release();
        }
    }

    async getInquiries() {
        const [rows]: any = await pool.execute(`
            SELECT
                i.id, i.customer_name, i.customer_phone, i.description, i.urgency, i.city, i.status, i.created_at,
                sc.name_en as category_name,
                tp.name as technician_name
            FROM customer_inquiries i
            LEFT JOIN service_categories sc ON i.category_id = sc.id
            LEFT JOIN technician_profiles tp ON i.technician_id = tp.id
            ORDER BY i.created_at DESC
            LIMIT 50
        `);
        return rows;
    }

    async updateInquiryStatus(id: number, status: string) {
        await pool.execute(`UPDATE customer_inquiries SET status = ? WHERE id = ?`, [status, id]);
        return { success: true, message: `Inquiry status updated to ${status}` };
    }

    async getQuarantinedReviews() {
        const [rows]: any = await pool.execute(`
            SELECT r.*, j.request_id, u_rev.email AS reviewer_email, u_tgt.email AS target_email
            FROM reviews r
            JOIN jobs j ON r.job_id = j.id
            JOIN users u_rev ON r.reviewer_id = u_rev.id
            JOIN users u_tgt ON r.target_id = u_tgt.id
            WHERE r.status = 'QUARANTINED'
            ORDER BY r.created_at DESC
        `);
        return rows;
    }

    async updateReviewStatus(id: number, status: 'PUBLISHED' | 'QUARANTINED' | 'DISPUTED') {
        await pool.execute(`UPDATE reviews SET status = ? WHERE id = ?`, [status, id]);
        return { success: true, message: `Review status updated to ${status}` };
    }
}

export const adminService = new AdminService();
