/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        pashe: {
          bg: '#090D16',
          surface: '#111827',
          card: '#161F30',
          pink: '#FF2E7E',
          aqua: '#22D3EE',
          sapphire: '#3B82F6',
        },
      },
    },
  },
  plugins: [],
};
