import { initializeApp } from "firebase/app";
import { getMessaging, getToken, onMessage } from "firebase/messaging";

// Replace these with your actual Firebase project configuration
const firebaseConfig = {
  apiKey: "AIzaSyAO6Y_85j4jKNJ1bfRZMPd3BXuuIUXjUyg",
  authDomain: "khivision-2460a.firebaseapp.com",
  projectId: "khivision-2460a",
  storageBucket: "khivision-2460a.firebasestorage.app",
  messagingSenderId: "1027480606233",
  appId: "1:1027480606233:web:e27605c0ccaa369c6f3c88",
  measurementId: "G-GXKHN1ZY67"
};

// Initialize Firebase
const app = initializeApp(firebaseConfig);

// Initialize Firebase Cloud Messaging and get a reference to the service
let messaging: any = null;
try {
  messaging = getMessaging(app);
} catch (error) {
  console.error("Firebase Messaging not supported:", error);
}

export const requestNotificationPermission = async () => {
  try {
    console.log('Requesting notification permission...');
    const permission = await Notification.requestPermission();
    if (permission === 'granted') {
      console.log('Notification permission granted.');
      if (messaging) {
        // You'll need to generate a VAPID key from Firebase Console
        const currentToken = await getToken(messaging, { 
          vapidKey: 'BOM9TKahxUB_1nr1ZwIjtflWBMrIZMVkRCjiyD-LiBYawPO6jWcJcOtkX-9MtJaXBkZ6vmLvwkXKIrDMT6vCw0Y' 
        });
        
        if (currentToken) {
          console.log('FCM Token:', currentToken);
          // Return token so we can send it to our backend
          return currentToken;
        } else {
          console.log('No registration token available. Request permission to generate one.');
          return null;
        }
      }
    } else {
      console.log('Unable to get permission to notify.');
    }
  } catch (error) {
    console.error('An error occurred while retrieving token. ', error);
  }
  return null;
};

export const onMessageListener = () =>
  new Promise((resolve) => {
    if (messaging) {
      onMessage(messaging, (payload) => {
        console.log("Message received. ", payload);
        resolve(payload);
      });
    }
  });

export { app, messaging };
