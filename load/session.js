import http from 'k6/http';
import { check } from 'k6';
export const options = {
  vus: 10,
  duration: '20s',
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
    checks: ['rate>0.99'],
  },
};
export default function () {
  const r = http.get(`${__ENV.BASE_URL || 'http://localhost:8080'}/api/session`);
  check(r, {'status 200': (v) => v.status === 200});
}
