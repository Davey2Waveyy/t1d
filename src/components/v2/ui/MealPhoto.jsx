import { useEffect, useState } from 'react';
import { getPhotoUrl } from '../../../lib/mealPhotos';

export function usePhotoUrl(photo_id) {
  const [url, setUrl] = useState(null);

  useEffect(() => {
    let cancelled = false;
    let objectUrl = null;
    setUrl(null);
    if (!photo_id) return undefined;
    getPhotoUrl(photo_id).catch(() => null).then((next) => {
      if (cancelled) {
        if (next) URL.revokeObjectURL(next);
        return;
      }
      objectUrl = next;
      setUrl(next);
    });
    return () => {
      cancelled = true;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [photo_id]);

  return url;
}

export default function MealPhoto({ photoId, size = 40, alt = '', className = '' }) {
  const url = usePhotoUrl(photoId);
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
