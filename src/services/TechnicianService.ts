import pool from '../config/db';

export interface AvailableTechnicianQuery {
    categoryId?: number;
    latitude?: number;
    longitude?: number;
    maxDistanceKm?: number;
    search?: string;
    verificationStatus?: string;
}

export class TechnicianService {
    // Default fallback Sri Lankan technicians if DB is empty or during initial boot
    private defaultSampleTechnicians = [
        {
            id: 1,
            user_id: 101,
            name: 'Sunil Wickramasinghe',
            phone: '+94771234567',
            bio: 'Certified Master Electrician with 14+ years experience. Single/three phase panels, short-circuit diagnostics, solar inverter wiring.',
            verification_status: 'PRO',
            rating: 4.95,
            total_reviews: 64,
            completed_jobs_count: 82,
            latitude: 6.9271, // Colombo 03
            longitude: 79.8612,
            service_radius: 25,
            is_available: 1,
            categories: [
                { id: 14, name_en: 'Electrical & Wiring', name_si: 'විදුලි කාර්මික' },
                { id: 16, name_en: 'AC & Refrigeration', name_si: 'වායු සමීකරණ සහ ශීතකරණ' }
            ]
        },
        {
            id: 2,
            user_id: 102,
            name: 'Kusal Perera',
            phone: '+94719876543',
            bio: 'Expert plumbing contractor. Leak detection, bathroom fittings, water pump installations, and overhead tank cleaning.',
            verification_status: 'TRUSTED',
            rating: 4.88,
            total_reviews: 42,
            completed_jobs_count: 55,
            latitude: 6.8728, // Dehiwala / Mount Lavinia
            longitude: 79.8806,
            service_radius: 20,
            is_available: 1,
            categories: [
                { id: 15, name_en: 'Plumbing & Water Systems', name_si: 'ජලනල කාර්මික' }
            ]
        },
        {
            id: 3,
            user_id: 103,
            name: 'Nuwan Bandara',
            phone: '+94765432109',
            bio: 'Tree cutting, coconut harvesting, garden landscaping & grass clearing with professional power saws & safety ropes.',
            verification_status: 'PRO',
            rating: 4.92,
            total_reviews: 37,
            completed_jobs_count: 49,
            latitude: 6.8480, // Nugegoda / Maharagama
            longitude: 79.9265,
            service_radius: 30,
            is_available: 1,
            categories: [
                { id: 1, name_en: 'Tree Pruning & Felling', name_si: 'ගස් වල අතු කැපීම සහ ගස් කැපීම' },
                { id: 2, name_en: 'Grass Cutting & Lawn Care', name_si: 'තණකොළ කැපීම සහ ගෙවතු පිරිසිදු කිරීම' }
            ]
        },
        {
            id: 4,
            user_id: 104,
            name: 'Mahinda Kumara',
            phone: '+94783321144',
            bio: 'Emergency breakdown assistance, car mechanic, battery jumpstart & mobile tyre service across Colombo & Gampaha.',
            verification_status: 'BASIC_VERIFIED',
            rating: 4.75,
            total_reviews: 19,
            completed_jobs_count: 24,
            latitude: 6.9934, // Kelaniya / Peliyagoda
            longitude: 79.9142,
            service_radius: 25,
            is_available: 1,
            categories: [
                { id: 9, name_en: 'Mobile Mechanic / Breakdown Assistance', name_si: 'හදිසි වාහන අලුත්වැඩියාව' },
                { id: 10, name_en: 'Battery Jumpstart & Replacement', name_si: 'බැටරි ආරෝපණය සහ මාරු කිරීම' }
            ]
        },
        {
            id: 5,
            user_id: 105,
            name: 'Dharmasena Senanayake',
            phone: '+94702223344',
            bio: 'Masonry, wall plastering, roof waterproofing, bathroom tile repairs and gutter maintenance. 18 years in civil repair work.',
            verification_status: 'PRO',
            rating: 4.97,
            total_reviews: 58,
            completed_jobs_count: 73,
            latitude: 6.9015, // Rajagiriya / Battaramulla
            longitude: 79.9075,
            service_radius: 20,
            is_available: 1,
            categories: [
                { id: 18, name_en: 'Masonry, Tiling & Civil Repairs', name_si: 'පෙදරේරු සහ ටයිල්' }
            ]
        },
        {
            id: 6,
            user_id: 106,
            name: 'Chaminda Rathnayake',
            phone: '+94726667788',
            bio: 'Domestic & commercial deep cleaning, water tank pressure washing, sofa shampooing. We bring all machines and chemicals.',
            verification_status: 'TRUSTED',
            rating: 4.82,
            total_reviews: 28,
            completed_jobs_count: 36,
            latitude: 6.8649, // Kohuwala / Boralesgamuwa
            longitude: 79.9013,
            service_radius: 20,
            is_available: 1,
            categories: [
                { id: 5, name_en: 'Deep House Cleaning', name_si: 'නිවෙස් ගැඹුරින් පිරිසිදු කිරීම' },
                { id: 7, name_en: 'Water Tank & Roof Cleaning', name_si: 'වතුර ටැංකි සහ වහල පිරිසිදු කිරීම' }
            ]
        }
    ];

    private calculateDistance(lat1: number, lon1: number, lat2: number, lon2: number): number {
        const R = 6371; // Earth radius in km
        const dLat = (lat2 - lat1) * Math.PI / 180;
        const dLon = (lon2 - lon1) * Math.PI / 180;
        const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                  Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
                  Math.sin(dLon / 2) * Math.sin(dLon / 2);
        const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return Math.round((R * c) * 10) / 10;
    }

    async findNearby(categoryId: number, latitude: number, longitude: number, maxDistanceKm: number = 20) {
        try {
            const query = `
                SELECT t.id, t.user_id, t.name, t.avatar_url, t.bio, t.rating, t.total_reviews, t.completed_jobs_count,
                       t.verification_status, t.police_report_status, t.latitude, t.longitude, t.service_radius,
                       (t.featured_until IS NOT NULL AND t.featured_until > NOW()) AS is_featured,
                       (t.subscription_expires_at IS NOT NULL AND t.subscription_expires_at > NOW()) AS is_subscribed,
                       (6371 * acos(LEAST(1.0, GREATEST(-1.0, cos(radians(?)) * cos(radians(t.latitude)) * cos(radians(t.longitude) - radians(?)) + sin(radians(?)) * sin(radians(t.latitude)))))) AS distance
                FROM technician_profiles t
                JOIN technician_services ts ON t.id = ts.technician_id
                WHERE ts.category_id = ? 
                AND t.verification_status IN ('BASIC_VERIFIED', 'TRUSTED', 'PRO')
                AND t.is_available = TRUE
                HAVING distance <= t.service_radius AND distance <= ?
                ORDER BY is_featured DESC, is_subscribed DESC,
                         (CASE t.verification_status WHEN 'PRO' THEN 3 WHEN 'TRUSTED' THEN 2 ELSE 1 END) DESC,
                         distance ASC, t.rating DESC
            `;

            const [rows]: any = await pool.execute(query, [latitude, longitude, latitude, categoryId, maxDistanceKm]);
            if (rows && rows.length > 0) {
                return rows.map((row: any) => ({
                    ...row,
                    is_featured: Boolean(Number(row.is_featured)),
                    is_subscribed: Boolean(Number(row.is_subscribed)),
                    distance: row.distance !== null ? Math.round(row.distance * 10) / 10 : null
                }));
            }
        } catch (err) {
            console.warn('Database query failed in findNearby, falling back to cached sample data:', err);
        }

        // Fallback filter
        return this.defaultSampleTechnicians
            .filter(t => t.categories.some(c => c.id === categoryId))
            .map(t => ({
                ...t,
                distance: this.calculateDistance(latitude, longitude, t.latitude, t.longitude)
            }))
            .filter(t => t.distance <= maxDistanceKm)
            .sort((a, b) => a.distance - b.distance)
            .map(({ phone: _phone, ...technician }) => technician);
    }

    async findAvailable(params: AvailableTechnicianQuery) {
        const { categoryId, latitude, longitude, maxDistanceKm = 50, search, verificationStatus } = params;

        try {
            let whereClauses: string[] = ["t.is_available = TRUE"];
            let selectParams: any[] = [];
            let whereParams: any[] = [];
            let havingParams: any[] = [];

            if (verificationStatus) {
                whereClauses.push("t.verification_status = ?");
                whereParams.push(verificationStatus);
            } else {
                whereClauses.push("t.verification_status IN ('BASIC_VERIFIED', 'TRUSTED', 'PRO')");
            }

            if (categoryId) {
                whereClauses.push("ts.category_id = ?");
                whereParams.push(categoryId);
            }

            if (search && search.trim() !== '') {
                whereClauses.push("(t.name LIKE ? OR t.bio LIKE ? OR sc.name_en LIKE ? OR sc.name_si LIKE ?)");
                const searchPattern = `%${search.trim()}%`;
                whereParams.push(searchPattern, searchPattern, searchPattern, searchPattern);
            }

            let distanceSelect = "NULL AS distance";
            let distanceOrderBy = "is_featured DESC, is_subscribed DESC, trust_rank DESC, t.rating DESC, t.completed_jobs_count DESC";
            let havingClause = "";

            if (latitude !== undefined && longitude !== undefined && !isNaN(latitude) && !isNaN(longitude)) {
                const safeRadius = Number.isFinite(Number(maxDistanceKm)) ? Math.min(200, Math.max(1, Number(maxDistanceKm))) : 50;
                distanceSelect = `(6371 * acos(LEAST(1.0, GREATEST(-1.0, cos(radians(?)) * cos(radians(t.latitude)) * cos(radians(t.longitude) - radians(?)) + sin(radians(?)) * sin(radians(t.latitude)))))) AS distance`;
                selectParams.push(latitude, longitude, latitude);
                havingClause = `HAVING distance <= ?`;
                havingParams.push(safeRadius);
                // Trust subscribers & featured workers get a search boost while keeping local distance relevance.
                distanceOrderBy = "is_featured DESC, is_subscribed DESC, trust_rank DESC, distance ASC, t.rating DESC, t.completed_jobs_count DESC";
            }

            const query = `
                SELECT 
                    t.id, t.user_id, t.name, t.avatar_url, t.bio, t.rating, t.total_reviews,
                    t.completed_jobs_count, t.verification_status, t.police_report_status,
                    t.latitude, t.longitude, t.service_radius, t.is_available,
                    (CASE t.verification_status WHEN 'PRO' THEN 3 WHEN 'TRUSTED' THEN 2 ELSE 1 END) AS trust_rank,
                    (MAX(t.featured_until) IS NOT NULL AND MAX(t.featured_until) > NOW()) AS is_featured,
                    MAX(t.featured_until) AS featured_until,
                    (MAX(t.subscription_expires_at) IS NOT NULL AND MAX(t.subscription_expires_at) > NOW()) AS is_subscribed,
                    ${distanceSelect},
                    COALESCE(
                        JSON_ARRAYAGG(
                            JSON_OBJECT('id', sc.id, 'name_en', sc.name_en, 'name_si', sc.name_si)
                        ), '[]'
                    ) AS categories
                FROM technician_profiles t
                LEFT JOIN technician_services ts ON t.id = ts.technician_id
                LEFT JOIN service_categories sc ON ts.category_id = sc.id
                WHERE ${whereClauses.join(' AND ')}
                GROUP BY t.id
                ${havingClause}
                ORDER BY ${distanceOrderBy}
            `;

            const [rows]: any = await pool.execute(query, [...selectParams, ...whereParams, ...havingParams]);
            if (rows && rows.length > 0) {
                return rows.map((row: any) => ({
                    ...row,
                    is_featured: Boolean(Number(row.is_featured)),
                    is_subscribed: Boolean(Number(row.is_subscribed)),
                    distance: row.distance !== null ? Math.round(row.distance * 10) / 10 : null,
                    categories: typeof row.categories === 'string' ? JSON.parse(row.categories) : row.categories
                }));
            }
        } catch (err) {
            console.warn('Database query failed in findAvailable, using sample technicians:', err);
        }

        // Return curated sample technicians if database rows are empty or not yet seeded
        let results = [...this.defaultSampleTechnicians];

        if (categoryId) {
            results = results.filter(t => t.categories.some(c => c.id === Number(categoryId)));
        }

        if (verificationStatus) {
            results = results.filter(t => t.verification_status === verificationStatus);
        }

        if (search && search.trim() !== '') {
            const s = search.toLowerCase();
            results = results.filter(t => 
                t.name.toLowerCase().includes(s) || 
                t.bio.toLowerCase().includes(s) ||
                t.categories.some(c => c.name_en.toLowerCase().includes(s) || c.name_si.includes(s))
            );
        }

        if (latitude !== undefined && longitude !== undefined && !isNaN(latitude) && !isNaN(longitude)) {
            results = results.map(t => ({
                ...t,
                distance: this.calculateDistance(latitude, longitude, t.latitude, t.longitude)
            }))
            .filter(t => t.distance <= maxDistanceKm)
            .sort((a, b) => a.distance - b.distance);
        } else {
            results.sort((a, b) => b.rating - a.rating);
        }

        return results.map(({ phone: _phone, ...technician }) => technician);
    }

    async submitCustomerInquiry(data: {
        customerName: string;
        customerPhone: string;
        categoryId?: number;
        technicianId?: number;
        description: string;
        urgency?: string;
        city?: string;
    }) {
        const insertSql = `
            INSERT INTO customer_inquiries (customer_name, customer_phone, category_id, technician_id, description, urgency, city)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        `;
        const [result]: any = await pool.execute(insertSql, [
            data.customerName,
            data.customerPhone,
            data.categoryId ?? null,
            data.technicianId ?? null,
            data.description,
            data.urgency || 'MEDIUM',
            data.city || 'Colombo'
        ]);

        return { id: result.insertId, success: true, message: 'Inquiry registered successfully' };
    }
}

export const technicianService = new TechnicianService();
