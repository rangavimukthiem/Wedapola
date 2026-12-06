import { Response } from 'express';
import { AuthRequest } from '../middleware/auth';
import { UploadedFile } from '../services/storage/StorageProvider';
import { storageService } from '../services/storage/StorageService';
import { userService } from '../services/UserService';

const AVATAR_TYPES = {
    'image/jpeg': { extension: 'jpg', signature: (buffer: Buffer) => buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff },
    'image/png': { extension: 'png', signature: (buffer: Buffer) => buffer.length >= 8 && buffer.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) },
    'image/webp': { extension: 'webp', signature: (buffer: Buffer) => buffer.length >= 12 && buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP' }
} as const;

export class UserController {
    async completeOnboarding(req: AuthRequest, res: Response): Promise<void> {
        const { name, phone, latitude, longitude } = req.body || {};
        if (typeof name !== 'string' || !name.trim() || name.trim().length > 255 ||
            typeof phone !== 'string' || !/^[+0-9()\-\s]{7,20}$/.test(phone.trim()) ||
            typeof latitude !== 'number' || typeof longitude !== 'number' ||
            !Number.isFinite(latitude) || !Number.isFinite(longitude) ||
            Number(latitude) < -90 || Number(latitude) > 90 || Number(longitude) < -180 || Number(longitude) > 180) {
            res.status(400).json({ error: 'Enter a valid name, phone number, and device location' });
            return;
        }
        try {
            const profile = await userService.completeOnboarding(
                req.user!.userId, name.trim(), phone.trim(), Number(latitude), Number(longitude)
            );
            res.status(200).json(profile);
        } catch (error: any) {
            const duplicatePhone = error?.code === 'ER_DUP_ENTRY';
            console.error('Profile onboarding save failed:', error);
            res.status(duplicatePhone ? 409 : 500).json({
                error: duplicatePhone ? 'This phone number is already linked to another account' : 'Could not save your profile'
            });
        }
    }

    async getMe(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const role = req.user!.activeRole;
            const profile = await userService.getUserProfile(userId, role);
            res.status(200).json(profile);
        } catch (error: any) {
            res.status(404).json({ error: error.message });
        }
    }

    async uploadAvatar(req: AuthRequest, res: Response): Promise<void> {
        const file = req.file;
        if (!file) {
            res.status(400).json({ error: 'Avatar image is required' });
            return;
        }

        const imageType = AVATAR_TYPES[file.mimetype as keyof typeof AVATAR_TYPES];
        if (!imageType || !imageType.signature(file.buffer)) {
            res.status(400).json({ error: 'Avatar must be a valid JPEG, PNG, or WebP image' });
            return;
        }

        const userId = req.user!.userId;
        let uploadedFile: Awaited<ReturnType<typeof storageService.uploadFile>> | undefined;
        try {
            const safeFile: UploadedFile = {
                ...file,
                originalname: `avatar.${imageType.extension}`
            };
            uploadedFile = await storageService.uploadFile(safeFile, userId, 'avatar', String(userId), 'PUBLIC');

            let oldAvatarKeys: string[];
            try {
                oldAvatarKeys = await userService.updateAvatar(userId, uploadedFile.url, uploadedFile.storageKey);
            } catch (error) {
                try {
                    const deleted = await storageService.deleteFile(uploadedFile.storageKey);
                    if (!deleted) {
                        console.error(`Failed to clean up unused avatar upload: ${uploadedFile.storageKey}`);
                    }
                } catch (cleanupError) {
                    console.error('Failed to clean up an unused avatar upload:', cleanupError);
                }
                throw error;
            }

            for (const oldKey of oldAvatarKeys) {
                try {
                    const deleted = await storageService.deleteFile(oldKey);
                    if (!deleted) {
                        console.error(`Failed to remove replaced avatar: ${oldKey}`);
                    }
                } catch (error) {
                    console.error(`Failed to remove replaced avatar: ${oldKey}`, error);
                }
            }

            res.status(200).json({ success: true, avatarUrl: uploadedFile.url });
        } catch (error) {
            console.error('Avatar upload error:', error);
            res.status(500).json({ error: 'Failed to update profile photo' });
        }
    }

    async updateCustomerProfile(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const { name, phone } = req.body;
            
            if (!name) {
                res.status(400).json({ error: 'Name is required' });
                return;
            }

            const updatedProfile = await userService.updateCustomerProfile(userId, name, phone);
            res.status(200).json(updatedProfile);
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to update profile' });
        }
    }

    async updateProfileName(req: AuthRequest, res: Response): Promise<void> {
        const name = req.body?.name;
        if (typeof name !== 'string' || !name.trim() || name.trim().length > 255) {
            res.status(400).json({ error: 'Name must be between 1 and 255 characters' });
            return;
        }
        try {
            const profile = await userService.updateProfileName(
                req.user!.userId,
                name.trim(),
                req.user!.activeRole
            );
            res.status(200).json(profile);
        } catch (error: any) {
            res.status(error.message === 'User not found' ? 404 : 500)
                .json({ error: error.message || 'Failed to update profile name' });
        }
    }

    async updateAvailability(req: AuthRequest, res: Response): Promise<void> {
        const isAvailable = req.body?.isAvailable;
        if (typeof isAvailable !== 'boolean') {
            res.status(400).json({ error: 'isAvailable must be a boolean' });
            return;
        }
        try {
            await userService.updateTechnicianAvailability(req.user!.userId, isAvailable);
            res.status(200).json({ success: true, isAvailable });
        } catch (error: any) {
            res.status(error.message === 'Technician profile not found' ? 404 : 500)
                .json({ error: error.message || 'Failed to update availability' });
        }
    }

    async updateTechnicianProfile(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const { name, phone, bio, latitude, longitude, service_radius } = req.body;

            if (!name || latitude === undefined || longitude === undefined) {
                res.status(400).json({ error: 'Name and location are required' });
                return;
            }

            const updatedProfile = await userService.updateTechnicianProfile(userId, {
                name, phone, bio, latitude, longitude, service_radius: service_radius || 10
            });
            
            res.status(200).json(updatedProfile);
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to update profile' });
        }
    }
}

export const userController = new UserController();
