import { OAuth2Client } from 'google-auth-library';
import jwt from 'jsonwebtoken';
import pool from '../config/db';

const client = new OAuth2Client(process.env.GOOGLE_CLIENT_ID);

export class AuthService {
    async verifyGoogleToken(token: string) {
        const ticket = await client.verifyIdToken({
            idToken: token,
            audience: process.env.GOOGLE_CLIENT_ID,
        });
        const payload = ticket.getPayload();
        return payload;
    }

    async findOrCreateUser(googleUserId: string, email: string, name: string, avatarUrl?: string) {
        const connection = await pool.getConnection();
        try {
            await connection.beginTransaction();

            const [rows]: any = await connection.execute(
                'SELECT * FROM users WHERE google_user_id = ? FOR UPDATE',
                [googleUserId]
            );

            let user = rows[0];
            if (!user) {
                const [result]: any = await connection.execute(
                    'INSERT INTO users (google_user_id, email, role) VALUES (?, ?, ?)',
                    [googleUserId, email, 'USER']
                );
                const [newUserRows]: any = await connection.execute(
                    'SELECT * FROM users WHERE id = ?',
                    [result.insertId]
                );
                user = newUserRows[0];
            }

            const [customerRows]: any = await connection.execute(
                'SELECT id FROM customer_profiles WHERE user_id = ? LIMIT 1',
                [user.id]
            );
            if (customerRows.length === 0) {
                const [workerRows]: any = await connection.execute(
                    'SELECT name, phone, avatar_url FROM technician_profiles WHERE user_id = ? LIMIT 1',
                    [user.id]
                );
                await connection.execute(
                    'INSERT INTO customer_profiles (user_id, name, phone, avatar_url) VALUES (?, ?, ?, ?)',
                    [user.id, workerRows[0]?.name || name, workerRows[0]?.phone || null, workerRows[0]?.avatar_url || avatarUrl || null]
                );
            } else if (avatarUrl) {
                await connection.execute(
                    'UPDATE customer_profiles SET avatar_url = COALESCE(avatar_url, ?) WHERE user_id = ?',
                    [avatarUrl, user.id]
                );
            }

            const [technicianRows]: any = await connection.execute(
                'SELECT id FROM technician_profiles WHERE user_id = ? LIMIT 1',
                [user.id]
            );
            if (technicianRows.length === 0) {
                const [customerProfileRows]: any = await connection.execute(
                    'SELECT name, phone, avatar_url FROM customer_profiles WHERE user_id = ? LIMIT 1',
                    [user.id]
                );
                const profile = customerProfileRows[0];
                await connection.execute(
                    `INSERT INTO technician_profiles (user_id, name, phone, avatar_url, verification_status)
                     VALUES (?, ?, ?, ?, 'PENDING')`,
                    [user.id, profile?.name || name, profile?.phone || null, profile?.avatar_url || avatarUrl || null]
                );
            } else if (avatarUrl) {
                await connection.execute(
                    'UPDATE technician_profiles SET avatar_url = COALESCE(avatar_url, ?) WHERE user_id = ?',
                    [avatarUrl, user.id]
                );
            }

            await connection.commit();
            return user;
        } catch (error) {
            await connection.rollback();
            throw error;
        } finally {
            connection.release();
        }
    }

    generateTokens(user: any) {
        const payload = {
            userId: user.id,
            role: user.role,
        };

        const accessToken = jwt.sign(
            payload, 
            process.env.JWT_SECRET || 'dev_jwt_secret', 
            { expiresIn: '15m' }
        );

        const refreshToken = jwt.sign(
            payload, 
            process.env.JWT_REFRESH_SECRET || 'dev_refresh_secret', 
            { expiresIn: '7d' }
        );

        return { accessToken, refreshToken };
    }

    refreshAccessToken(refreshToken: string): string | null {
        let payload: string | jwt.JwtPayload;
        try {
            payload = jwt.verify(
                refreshToken,
                process.env.JWT_REFRESH_SECRET || 'dev_refresh_secret'
            );
        } catch (error) {
            if (error instanceof jwt.JsonWebTokenError) {
                return null;
            }
            throw error;
        }

        if (
            typeof payload === 'string' ||
            typeof payload.userId !== 'number' ||
            typeof payload.role !== 'string'
        ) {
            return null;
        }

        return jwt.sign(
            { userId: payload.userId, role: payload.role },
            process.env.JWT_SECRET || 'dev_jwt_secret',
            { expiresIn: '15m' }
        );
    }
}

export const authService = new AuthService();
