import { useEffect, useState } from 'react';
import { getPhotoUrl } from '../../../lib/mealPhotos';

// photo_id: on-device IndexedDB key or an account storage path; photo_path: account copy as fallback.
export function usePhotoUrl(photo_id, photo_path = null) {
  const [url, setUrl] = useState(null);

  useEffect(() => {
    let cancelled = false;
    let objectUrl = null;
    // Only blob: URLs are ours to revoke; signed URLs are shared through the session cache.
    const release = (u) => { if (u?.startsWith('blob:')) URL.revokeObjectURL(u); };
    setUrl(null);
    if (!photo_id && !photo_path) return undefined;
    getPhotoUrl(photo_id, photo_path).catch(() => null).then((next) => {
      if (cancelled) {
        release(next);
        return;
      }
      objectUrl = next;
      setUrl(next);
    });
    return () => {
      cancelled = true;
      release(objectUrl);
    };
  }, [photo_id, photo_path]);

  return url;
}

export default function MealPhoto({ photoId, photoPath = null, size = 40, alt = '', className = '' }) {
  const url = usePhotoUrl(photoId, photoPath);
  if (!url) return null;
  return (
    <img
      src={url}
      alt={alt}
      width={size}
      height={size}
      style={{ width: size, height: size }}
      className={`shrink-0 rounded-lg object-cover ${className}`}
    />
  );
}
