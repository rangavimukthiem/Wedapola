import { Response } from 'express';
import { AuthRequest } from '../middleware/auth';
import pool from '../config/db';
import { storageService } from '../services/storage/StorageService';
import { notificationService } from '../services/NotificationService';

const ALLOWED_DOC_TYPES = [
    'nic_front',
    'nic_back',
    'selfie',
    'address_proof',
    'nvq_cert',
    'police_report'
] as const;

type DocType = typeof ALLOWED_DOC_TYPES[number];

const DOC_COLUMN_MAP: Record<DocType, string> = {
    nic_front: 'nic_front_key',
    nic_back: 'nic_back_key',
    selfie: 'selfie_key',
    address_proof: 'address_proof_key',
    nvq_cert: 'nvq_cert_key',
    police_report: 'police_report_key'
};

export class KycController {
    async getStatus(req: AuthRequest, res: Response): Promise<void> {
        try {
            const [rows]: any = await pool.execute(
                `SELECT verification_status, kyc_rejection_reason, kyc_submitted_at, is_available,
                        nic_front_key IS NOT NULL AS has_nic_front,
                        nic_back_key IS NOT NULL AS has_nic_back,
                        selfie_key IS NOT NULL AS has_selfie,
                        quote_credits,
                        (featured_until IS NOT NULL AND featured_until > NOW()) AS is_featured,
                        featured_until,
                        (subscription_expires_at IS NOT NULL AND subscription_expires_at > NOW()) AS has_active_subscription,
                        subscription_plan_code,
                        subscription_expires_at,
                        subscription_quotes_remaining,
                        (priority_alerts_until IS NOT NULL AND priority_alerts_until > NOW()) AS has_priority_alerts
                 FROM technician_profiles WHERE user_id = ? LIMIT 1`,
                [req.user!.userId]
            );
            if (rows.length === 0) {
                res.status(404).json({ error: 'Worker profile not found' });
                return;
            }
            res.status(200).json(rows[0]);
        } catch (error) {
            console.error('KYC status error:', error);
            res.status(500).json({ error: 'Failed to load KYC status' });
        }
    }

    async uploadDocument(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const docType = req.body.docType as DocType;
            const file = req.file;

            if (!file) {
                res.status(400).json({ error: 'Document file is required' });
                return;
            }

            if (!docType || !ALLOWED_DOC_TYPES.includes(docType)) {
                res.status(400).json({ error: `docType must be one of: ${ALLOWED_DOC_TYPES.join(', ')}` });
                return;
            }

            const isIdentityImage = ['nic_front', 'nic_back', 'selfie'].includes(docType);
            if (isIdentityImage && !['image/jpeg', 'image/png', 'image/webp'].includes(file.mimetype)) {
                res.status(400).json({ error: 'NIC and selfie documents must be JPEG, PNG, or WebP images captured by the app' });
                return;
            }
            if (!isIdentityImage && !['image/jpeg', 'image/png', 'image/webp', 'application/pdf'].includes(file.mimetype)) {
                res.status(400).json({ error: 'Unsupported document format' });
                return;
            }

            const [techRows]: any = await pool.execute(
                'SELECT id FROM technician_profiles WHERE user_id = ?',
                [userId]
            );
            if (techRows.length === 0) {
                res.status(404).json({ error: 'Technician profile not found. Create your technician profile first.' });
                return;
            }
            const techId = techRows[0].id;

            const result = await storageService.uploadFile(
                file,
                userId,
                `kyc_${docType}`,
                String(techId),
                'PRIVATE'
            );

            const col = DOC_COLUMN_MAP[docType];
            if (docType === 'police_report') {
                await pool.execute(
                    `UPDATE technician_profiles
                     SET ${col} = ?, police_report_status = 'RECEIPT_SUBMITTED',
                         verification_status = 'PENDING', kyc_submitted_at = NULL
                     WHERE id = ?`,
                    [result.storageKey, techId]
                );
            } else {
                await pool.execute(
                    `UPDATE technician_profiles
                     SET ${col} = ?, verification_status = 'PENDING', kyc_submitted_at = NULL
                     WHERE id = ?`,
                    [result.storageKey, techId]
                );
            }

            res.status(200).json({
                success: true,
                docType,
                storageKey: result.storageKey
            });
        } catch (error: any) {
            console.error('KYC upload error:', error);
            res.status(500).json({ error: 'Failed to upload KYC document' });
        }
    }

    async submitKycDetails(req: AuthRequest, res: Response): Promise<void> {
        let connection;
        try {
            const userId = req.user!.userId;
            const {
                name,
                phone,
                bio,
                nicNumber,
                qualifications,
                referenceLinks = [],
                categoryIds,
                serviceRadius = 15,
                guarantorName,
                guarantorPhone
            } = req.body;
            const normalizedNic = typeof nicNumber === 'string' ? nicNumber.trim() : '';

            if (![name, phone, bio, qualifications].every((value) => typeof value === 'string' && value.trim())) {
                res.status(400).json({ error: 'Name, phone, worker bio, and qualifications are required' });
                return;
            }
            if (!/^([0-9]{9}[vVxX]|[0-9]{12})$/.test(normalizedNic)) {
                res.status(400).json({ error: 'Invalid Sri Lankan NIC format (expected 9 digits + V/X or 12 digits)' });
                return;
            }
            if (!/^[+0-9()\-\s]{7,20}$/.test(phone.trim())) {
                res.status(400).json({ error: 'Enter a valid phone number' });
                return;
            }
            if (name.trim().length > 255 || bio.trim().length > 5000 || qualifications.trim().length > 5000) {
                res.status(400).json({ error: 'Worker profile fields exceed the allowed length' });
                return;
            }
            if (!Number.isInteger(Number(serviceRadius)) || Number(serviceRadius) < 5 || Number(serviceRadius) > 50) {
                res.status(400).json({ error: 'Service radius must be between 5 and 50 km' });
                return;
            }
            if (!Array.isArray(categoryIds) || categoryIds.length === 0 || categoryIds.length > 10) {
                res.status(400).json({ error: 'Select between 1 and 10 worker skills' });
                return;
            }
            const normalizedCategoryIds = [...new Set(categoryIds.map(Number))];
            if (normalizedCategoryIds.some((id) => !Number.isInteger(id) || id < 1)) {
                res.status(400).json({ error: 'Worker skill IDs are invalid' });
                return;
            }
            if (!Array.isArray(referenceLinks) || referenceLinks.length > 5 || referenceLinks.some((link) => {
                if (typeof link !== 'string' || link.length > 500) return true;
                try {
                    return new URL(link.trim()).protocol !== 'https:';
                } catch {
                    return true;
                }
            })) {
                res.status(400).json({ error: 'Reference links must be valid HTTPS URLs (up to 5)' });
                return;
            }

            connection = await pool.getConnection();
            await connection.beginTransaction();
            const [profileRows]: any = await connection.execute(
                `SELECT id, nic_front_key, nic_back_key, selfie_key
                 FROM technician_profiles WHERE user_id = ? FOR UPDATE`,
                [userId]
            );
            if (profileRows.length === 0) {
                await connection.rollback();
                res.status(404).json({ error: 'Worker profile not found' });
                return;
            }
            const profile = profileRows[0];
            if (!profile.nic_front_key || !profile.nic_back_key || !profile.selfie_key) {
                await connection.rollback();
                res.status(400).json({ error: 'Upload your NIC front, NIC back, and selfie images before submitting KYC' });
                return;
            }
            const [documentRows]: any = await connection.execute(
                `SELECT COUNT(DISTINCT storage_key) AS count
                 FROM storage_files
                 WHERE owner_id = ? AND visibility = 'PRIVATE'
                   AND (
                       (storage_key = ? AND entity_type = 'kyc_nic_front') OR
                       (storage_key = ? AND entity_type = 'kyc_nic_back') OR
                       (storage_key = ? AND entity_type = 'kyc_selfie')
                   )`,
                [userId, profile.nic_front_key, profile.nic_back_key, profile.selfie_key]
            );
            if (documentRows[0].count !== 3) {
                await connection.rollback();
                res.status(400).json({ error: 'One or more identity documents are unavailable; upload them again' });
                return;
            }

            const placeholders = normalizedCategoryIds.map(() => '?').join(', ');
            const [categories]: any = await connection.execute(
                `SELECT id FROM service_categories WHERE id IN (${placeholders})`,
                normalizedCategoryIds
            );
            if (categories.length !== normalizedCategoryIds.length) {
                await connection.rollback();
                res.status(400).json({ error: 'One or more selected worker skills do not exist' });
                return;
            }

            await connection.execute(
                `UPDATE technician_profiles
                 SET name = ?, phone = ?, bio = ?, nic_number = ?, qualifications = ?,
                     reference_links = ?, guarantor_name = ?, guarantor_phone = ?, service_radius = ?,
                     verification_status = 'PENDING', kyc_submitted_at = CURRENT_TIMESTAMP,
                     kyc_rejection_reason = NULL
                 WHERE id = ?`,
                [
                    name.trim(),
                    phone.trim(),
                    bio.trim(),
                    normalizedNic,
                    qualifications.trim(),
                    JSON.stringify(referenceLinks.map((link: string) => link.trim())),
                    typeof guarantorName === 'string' ? guarantorName.trim() || null : null,
                    typeof guarantorPhone === 'string' ? guarantorPhone.trim() || null : null,
                    Number(serviceRadius),
                    profile.id
                ]
            );
            await connection.execute('DELETE FROM technician_services WHERE technician_id = ?', [profile.id]);
            for (const categoryId of normalizedCategoryIds) {
                await connection.execute(
                    'INSERT INTO technician_services (technician_id, category_id) VALUES (?, ?)',
                    [profile.id, categoryId]
                );
            }
            await connection.execute(
                'UPDATE customer_profiles SET name = ?, phone = ? WHERE user_id = ?',
                [name.trim(), phone.trim(), userId]
            );
            await connection.commit();

            res.status(200).json({ success: true, message: 'KYC submitted for admin review', status: 'PENDING' });
        } catch (error: any) {
            if (connection) await connection.rollback();
            console.error('KYC details error:', error);
            res.status(500).json({ error: 'Failed to save KYC details' });
        } finally {
            connection?.release();
        }
    }

    async registerFcmToken(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const { fcmToken, deviceType } = req.body;

            if (!fcmToken) {
                res.status(400).json({ error: 'fcmToken is required' });
                return;
            }

            const [techRows]: any = await pool.execute(
                'SELECT id FROM technician_profiles WHERE user_id = ?',
                [userId]
            );
            if (techRows.length === 0) {
                res.status(404).json({ error: 'Technician profile not found' });
                return;
            }

            await notificationService.registerWorkerDevice(techRows[0].id, fcmToken, deviceType || 'ANDROID');
            res.status(200).json({ success: true });
        } catch (error: any) {
            console.error('FCM registration error:', error);
            res.status(500).json({ error: 'Failed to register device token' });
        }
    }

    async getNotifications(req: AuthRequest, res: Response): Promise<void> {
        try {
            const items = await notificationService.getUserNotifications(req.user!.userId);
            res.status(200).json(items);
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to load notifications' });
        }
    }

    async markNotificationRead(req: AuthRequest, res: Response): Promise<void> {
        try {
            const id = parseInt(req.params.id as string, 10);
            await notificationService.markAsRead(id, req.user!.userId);
            res.status(200).json({ success: true });
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to mark notification read' });
        }
    }

    async markAllNotificationsRead(req: AuthRequest, res: Response): Promise<void> {
        try {
            await notificationService.markAllAsRead(req.user!.userId);
            res.status(200).json({ success: true });
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to mark notifications read' });
        }
    }
}

export const kycController = new KycController();
