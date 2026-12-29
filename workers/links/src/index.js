import { handleRequest } from './handler.js';

export default {
  fetch(request) {
    return handleRequest(request);
  },
};
