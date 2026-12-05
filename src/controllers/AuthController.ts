import { Request, Response } from 'express';
import { authService } from '../services/AuthService';

export class AuthController {
    async googleLogin(req: Request, res: Response): Promise<void> {
        try {
            const { token } = req.body;
            
            if (!token) {
                res.status(400).json({ error: 'Token is required' });
                return;
            }

            const payload = await authService.verifyGoogleToken(token);
            
            if (!payload || !payload.sub || !payload.email) {
                res.status(401).json({ error: 'Invalid Google token' });
                return;
            }

            const user = await authService.findOrCreateUser(
                payload.sub, 
                payload.email, 
                payload.name || 'User',
                payload.picture
            );

            const tokens = authService.generateTokens(user);

            res.status(200).json({
                user: {
                    id: user.id,
                    email: user.email,
                    role: user.role,
                    capabilities: user.role === 'ADMIN' ? ['ADMIN'] : ['CLIENT', 'WORKER'],
                    avatarUrl: payload.picture || null,
                    status: user.status
                },
                tokens
            });
        } catch (error) {
            const message = error instanceof Error ? error.message : '';
            if (message.includes('Token used too late')) {
                res.status(401).json({
                    error: 'Google ID token expired. Please sign in again.',
                    code: 'GOOGLE_ID_TOKEN_EXPIRED'
                });
                return;
            }
            console.error(
                'Login error:',
                error instanceof Error ? error.name : 'Unknown error'
            );
            res.status(500).json({ error: 'Authentication failed' });
        }
    }

    refresh(req: Request, res: Response): void {
        const refreshToken = req.body?.refreshToken;
        if (typeof refreshToken !== 'string' || refreshToken.length === 0) {
            res.status(400).json({ error: 'Refresh token is required' });
            return;
        }

        const accessToken = authService.refreshAccessToken(refreshToken);
        if (!accessToken) {
            res.status(401).json({ error: 'Invalid or expired refresh token' });
            return;
        }

        res.status(200).json({ accessToken });
    }
}

export const authController = new AuthController();
