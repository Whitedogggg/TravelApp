[out:json][timeout:90];
(
  nwr(around:6000,11.9404,108.4383)[name][amenity~"^(restaurant|fast_food|cafe)$"];
  nwr(around:15000,11.9404,108.4383)[name][tourism~"^(attraction|viewpoint|museum|hotel|hostel|guest_house|motel|resort)$"];
  nwr(around:15000,11.9404,108.4383)[name][natural=waterfall];
  nwr(around:15000,11.9404,108.4383)[name][amenity=marketplace];
);
out center tags;
