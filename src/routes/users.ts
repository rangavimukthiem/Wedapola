import { Router } from 'express';
import multer from 'multer';
import { userController } from '../controllers/UserController';
import { authenticateToken } from '../middleware/auth';

const router = Router();
const avatarUpload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: 5 * 1024 * 1024, files: 1 }
}).single('avatar');

// All user routes require authentication
router.use(authenticateToken);

router.get('/me', userController.getMe.bind(userController));
router.put('/me/onboarding', userController.completeOnboarding.bind(userController));
router.put('/me/profile', userController.updateProfileName.bind(userController));
router.put('/me/availability', userController.updateAvailability.bind(userController));
router.post('/me/avatar', (req, res, next) => {
    avatarUpload(req, res, (error) => {
        if (!error) {
            next();
            return;
        }
        if (error instanceof multer.MulterError) {
            const status = error.code === 'LIMIT_FILE_SIZE' ? 413 : 400;
            res.status(status).json({ error: status === 413 ? 'Avatar must be 5 MB or smaller' : 'Invalid avatar upload' });
            return;
        }
        console.error('Avatar upload parsing error:', error);
        res.status(400).json({ error: 'Invalid avatar upload' });
    });
}, userController.uploadAvatar.bind(userController));
router.put('/customer-profile', userController.updateCustomerProfile.bind(userController));
router.put('/technician-profile', userController.updateTechnicianProfile.bind(userController));

export default router;
