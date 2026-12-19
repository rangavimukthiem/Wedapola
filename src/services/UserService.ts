import pool from '../config/db';

export class UserService {
    async updateAvatar(userId: number, avatarUrl: string, newStorageKey: string): Promise<string[]> {
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();
            const [userRows]: any = await connection.execute(
                'SELECT id FROM users WHERE id = ? FOR UPDATE',
                [userId]
            );
            if (userRows.length === 0) {
                throw new Error('User not found');
            }

            const [profileRows]: any = await connection.execute(
                `SELECT
                    (SELECT COUNT(*) FROM customer_profiles WHERE user_id = ?) AS customer_count,
                    (SELECT COUNT(*) FROM technician_profiles WHERE user_id = ?) AS worker_count`,
                [userId, userId]
            );
            if (profileRows[0].customer_count === 0 || profileRows[0].worker_count === 0) {
                throw new Error('User profiles are incomplete');
            }

            const [oldAvatarRows]: any = await connection.execute(
                `SELECT storage_key FROM storage_files
                 WHERE owner_id = ? AND entity_type = 'avatar' AND entity_id = ?
                   AND visibility = 'PUBLIC' AND storage_key <> ?`,
                [userId, userId, newStorageKey]
            );

            await connection.execute(
                'UPDATE customer_profiles SET avatar_url = ? WHERE user_id = ?',
                [avatarUrl, userId]
            );
            await connection.execute(
                'UPDATE technician_profiles SET avatar_url = ? WHERE user_id = ?',
                [avatarUrl, userId]
            );
            await connection.commit();
            return oldAvatarRows.map((row: { storage_key: string }) => row.storage_key);
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }

    async getUserProfile(userId: number, role: string) {
        const [userRows]: any = await pool.execute('SELECT id, email, role, status FROM users WHERE id = ?', [userId]);
        if (userRows.length === 0) throw new Error('User not found');
        const user = userRows[0];

        const [customerRows]: any = await pool.execute(
            `SELECT cp.*,
                    (SELECT COUNT(*) FROM reviews r WHERE r.target_id = cp.user_id AND r.reviewer_role = 'TECHNICIAN' AND r.status = 'PUBLISHED') AS total_reviews
             FROM customer_profiles cp
             WHERE cp.user_id = ? LIMIT 1`,
            [userId]
        );
        const [workerRows]: any = await pool.execute(
            `SELECT tp.*,
                    (tp.subscription_expires_at IS NOT NULL AND tp.subscription_expires_at > NOW()) AS has_active_subscription,
                    (tp.featured_until IS NOT NULL AND tp.featured_until > NOW()) AS is_featured
             FROM technician_profiles tp
             WHERE tp.user_id = ? LIMIT 1`,
            [userId]
        );
        const customerProfile = customerRows[0] || null;
        const workerProfile = workerRows[0] || null;
        const hasActiveSubscription = Boolean(Number(workerProfile?.has_active_subscription || 0));

        return {
            ...user,
            capabilities: user.role === 'ADMIN' ? ['ADMIN'] : ['CLIENT', 'WORKER'],
            isAdFree: hasActiveSubscription,
            hasActiveSubscription,
            subscriptionPlanCode: hasActiveSubscription ? (workerProfile?.subscription_plan_code || null) : null,
            subscriptionExpiresAt: hasActiveSubscription ? (workerProfile?.subscription_expires_at || null) : null,
            profile: role === 'TECHNICIAN' ? workerProfile : customerProfile,
            customerProfile,
            workerProfile
        };
    }

    async updateCustomerProfile(userId: number, name: string, phone: string) {
        await pool.execute(
            'UPDATE customer_profiles SET name = ?, phone = ? WHERE user_id = ?',
            [name, phone, userId]
        );
        return this.getUserProfile(userId, 'CUSTOMER');
    }

    async updateProfileName(userId: number, name: string, role: string) {
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();
            const [userRows]: any = await connection.execute(
                'SELECT id FROM users WHERE id = ? FOR UPDATE',
                [userId]
            );
            if (userRows.length === 0) throw new Error('User not found');

            await connection.execute(
                'UPDATE customer_profiles SET name = ? WHERE user_id = ?',
                [name, userId]
            );
            await connection.execute(
                'UPDATE technician_profiles SET name = ? WHERE user_id = ?',
                [name, userId]
            );
            await connection.commit();
            return this.getUserProfile(userId, role);
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }

    async completeOnboarding(userId: number, name: string, phone: string, latitude: number, longitude: number) {
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();
            const [userRows]: any = await connection.execute(
                'SELECT id FROM users WHERE id = ? FOR UPDATE', [userId]
            );
            if (userRows.length === 0) throw new Error('User not found');
            await connection.execute('UPDATE users SET phone = ? WHERE id = ?', [phone, userId]);
            await connection.execute(
                'UPDATE customer_profiles SET name = ?, phone = ?, latitude = ?, longitude = ? WHERE user_id = ?',
                [name, phone, latitude, longitude, userId]
            );
            await connection.execute(
                'UPDATE technician_profiles SET name = ?, phone = ?, latitude = ?, longitude = ? WHERE user_id = ?',
                [name, phone, latitude, longitude, userId]
            );
            await connection.commit();
            return this.getUserProfile(userId, 'CUSTOMER');
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }

    async updateTechnicianAvailability(userId: number, isAvailable: boolean) {
        const [profiles]: any = await pool.execute(
            'SELECT id FROM technician_profiles WHERE user_id = ? LIMIT 1',
            [userId]
        );
        if (profiles.length === 0) throw new Error('Technician profile not found');
        await pool.execute(
            'UPDATE technician_profiles SET is_available = ? WHERE user_id = ?',
            [isAvailable ? 1 : 0, userId]
        );
    }

    async updateTechnicianProfile(userId: number, data: any) {
        // Find existing or insert new profile
        const [existing]: any = await pool.execute('SELECT id FROM technician_profiles WHERE user_id = ?', [userId]);
        
        if (existing.length > 0) {
            await pool.execute(
                'UPDATE technician_profiles SET name = ?, phone = ?, bio = ?, latitude = ?, longitude = ?, service_radius = ? WHERE user_id = ?',
                [data.name, data.phone, data.bio, data.latitude, data.longitude, data.service_radius, userId]
            );
        } else {
            await pool.execute(
                'INSERT INTO technician_profiles (user_id, name, phone, bio, latitude, longitude, service_radius) VALUES (?, ?, ?, ?, ?, ?, ?)',
                [userId, data.name, data.phone, data.bio, data.latitude, data.longitude, data.service_radius]
            );
        }
        return this.getUserProfile(userId, 'TECHNICIAN');
    }
}

export const userService = new UserService();
