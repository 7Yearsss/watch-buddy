A throwaway certificate chain shaped like the App Store's (P-384 root and intermediate, P-256 leaf, Apple's marker
extensions), made with openssl for test/apple.test.ts (leaf-key.txt is the leaf's private key, PKCS#8). Nothing here is trusted anywhere: the server pins Apple's real root.
