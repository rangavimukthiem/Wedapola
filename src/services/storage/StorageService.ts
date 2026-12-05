import { StorageProvider, StorageResult, UploadedFile } from './StorageProvider';
import { LocalStorageProvider } from './LocalStorageProvider';
import { S3StorageProvider } from './S3StorageProvider';
import dotenv from 'dotenv';
import pool from '../../config/db';

dotenv.config();

export class StorageService {
    private readonly localProvider: LocalStorageProvider;
    private readonly s3Provider: S3StorageProvider;
    private readonly primaryProvider: StorageProvider;

    constructor() {
        const providerType = (process.env.STORAGE_PROVIDER || 'local').trim().toLowerCase();
        if (!['local', 's3', 'r2'].includes(providerType)) {
            throw new Error('STORAGE_PROVIDER must be local, s3, or r2');
        }

        this.localProvider = new LocalStorageProvider();
        this.s3Provider = new S3StorageProvider();
        if (providerType === 'r2' || providerType === 's3') {
            this.s3Provider.assertConfigured();
        }
        this.primaryProvider = providerType === 's3' || providerType === 'r2'
            ? this.s3Provider
            : this.localProvider;
    }

    async uploadFile(file: UploadedFile, ownerId: number, entityType: string, entityId: string, visibility: 'PUBLIC' | 'PRIVATE'): Promise<StorageResult> {
        const isKyc = entityType.startsWith('kyc_');
        let provider = this.primaryProvider;
        let result: StorageResult;
        try {
            result = await provider.upload(file, entityType, entityId);
        } catch (error) {
            if (!isKyc || provider === this.localProvider) {
                throw error;
            }
            console.error('Primary KYC storage upload failed; retrying on local storage', error);
            provider = this.localProvider;
            result = await provider.upload(file, entityType, entityId);
        }

        if (isKyc && result.storageProvider === 's3') {
            try {
                await this.localProvider.writeBackup(result.storageKey, file.buffer);
            } catch (backupError) {
                try {
                    await this.localProvider.delete(result.storageKey);
                } catch (cleanupError) {
                    console.error('Failed to clean up incomplete local KYC backup:', cleanupError);
                }
                try {
                    const deleted = await this.s3Provider.delete(result.storageKey, result.storageBucket);
                    if (!deleted) {
                        console.error('Failed to clean up KYC object after local backup failed:', result.storageKey);
                    }
                } catch (cleanupError) {
                    console.error('Failed to clean up KYC object after local backup failed:', cleanupError);
                }
                throw backupError;
            }
        }
        
        const query = `
            INSERT INTO storage_files 
            (owner_id, entity_type, entity_id, storage_provider, storage_bucket, storage_key, original_filename, mime_type, file_size, visibility)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `;
        
        try {
            await pool.execute(query, [
                ownerId,
                entityType,
                entityId,
                result.storageProvider,
                result.storageBucket || null,
                result.storageKey,
                file.originalname,
                file.mimetype,
                file.size ?? null,
                visibility
            ] as any);
        } catch (error) {
            try {
                const deleted = await provider.delete(result.storageKey, result.storageBucket);
                if (!deleted) {
                    console.error('Failed to clean up uploaded file after metadata insert failed:', result.storageKey);
                }
            } catch (cleanupError) {
                console.error('Failed to clean up uploaded file after metadata insert failed:', cleanupError);
            }
            if (isKyc && result.storageProvider === 's3') {
                try {
                    const backupDeleted = await this.localProvider.delete(result.storageKey);
                    if (!backupDeleted) {
                        console.error('Failed to clean up local KYC backup after metadata insert failed:', result.storageKey);
                    }
                } catch (cleanupError) {
                    console.error('Failed to clean up local KYC backup after metadata insert failed:', cleanupError);
                }
            }
            throw error;
        }

        // Override URL based on visibility if needed
        result.url = provider.getUrl(result.storageKey, visibility);
        return result;
    }

    async deleteFile(storageKey: string): Promise<boolean> {
        const [rows]: any = await pool.execute(
            'SELECT storage_provider, storage_bucket FROM storage_files WHERE storage_key = ? LIMIT 1',
            [storageKey]
        );
        if (rows.length === 0) return false;

        const provider = rows[0].storage_provider === 's3' || rows[0].storage_provider === 'r2'
            ? this.s3Provider
            : this.localProvider;
        const deleted = await provider.delete(storageKey, rows[0].storage_bucket);
        if (deleted) {
            await pool.execute(`DELETE FROM storage_files WHERE storage_key = ?`, [storageKey]);
        }
        
        return deleted;
    }

    getFileUrl(storageKey: string, visibility: 'PUBLIC' | 'PRIVATE'): string {
        return this.primaryProvider.getUrl(storageKey, visibility);
    }

    async readPrivateFile(storageKey: string, providerName: string, storageBucket?: string | null): Promise<Buffer> {
        if (providerName === 's3' || providerName === 'r2') {
            try {
                return await this.s3Provider.read(storageKey, storageBucket);
            } catch (primaryError) {
                console.error('Primary private file read failed; retrying local backup:', primaryError);
                try {
                    return await this.localProvider.read(storageKey);
                } catch (backupError) {
                    console.error('Local private file backup read failed:', backupError);
                    throw new Error('KYC document is unavailable from primary storage and its local backup');
                }
            }
        }
        if (providerName === 'local') return this.localProvider.read(storageKey);
        throw new Error(`Unsupported storage provider: ${providerName}`);
    }
}

export const storageService = new StorageService();
