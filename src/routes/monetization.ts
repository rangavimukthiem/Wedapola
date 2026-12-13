import { Router } from 'express';
import { monetizationController } from '../controllers/MonetizationController';
import { authenticateToken } from '../middleware/auth';

const router = Router();

router.use(authenticateToken);

router.get('/plans', monetizationController.getPlans.bind(monetizationController));
router.get('/wallet', monetizationController.getWallet.bind(monetizationController));
router.post('/purchase', monetizationController.purchasePlan.bind(monetizationController));

export default router;
