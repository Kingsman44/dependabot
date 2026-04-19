# frozen_string_literal: true

module EncryptHelper
  # Encrypt string
  #
  # @param [String] string
  # @return [String]
  def encrypt(string)
    len   = ActiveSupport::MessageEncryptor.key_len
    salt  = SecureRandom.hex(len)
    key   = ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base).generate_key(salt, len)
    crypt = ActiveSupport::MessageEncryptor.new(key)
    encrypted_data = crypt.encrypt_and_sign(string)

    "#{salt}$$#{encrypted_data}"
  end

  # Decrypt string
  #
  # @param [String] string
  # @return [String]
  def decrypt(string)
    salt, data = string.split("$$")

    return string unless salt && data

    len   = ActiveSupport::MessageEncryptor.key_len
    key   = ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base).generate_key(salt, len)
    crypt = ActiveSupport::MessageEncryptor.new(key)

    crypt.decrypt_and_verify(data)
  end

  # Encrypt value for proxy container using AES-256-GCM with deterministic key derivation.
  # Proxy decrypts using the same key derived from SECRET_KEY_BASE.
  #
  # @param plaintext [String]
  # @return [String] Base64-encoded iv + ciphertext + auth_tag
  def encrypt_for_proxy(plaintext)
    key = ActiveSupport::KeyGenerator
          .new(Rails.application.secret_key_base)
          .generate_key("dependabot-proxy-config", 32)

    cipher = OpenSSL::Cipher.new("aes-256-gcm")
    cipher.encrypt
    cipher.key = key
    iv = cipher.random_iv
    cipher.auth_data = ""
    ciphertext = cipher.update(plaintext) + cipher.final
    tag = cipher.auth_tag

    Base64.strict_encode64(iv + ciphertext + tag)
  end

  # Decrypt value encrypted by {encrypt_for_proxy}
  #
  # @param encoded [String] Base64-encoded iv + ciphertext + auth_tag
  # @return [String]
  def decrypt_for_proxy(encoded)
    key = ActiveSupport::KeyGenerator
          .new(Rails.application.secret_key_base)
          .generate_key("dependabot-proxy-config", 32)

    raw = Base64.strict_decode64(encoded)
    iv = raw[0, 12]
    tag = raw[-16, 16]
    ciphertext = raw[12...-16]

    decipher = OpenSSL::Cipher.new("aes-256-gcm")
    decipher.decrypt
    decipher.key = key
    decipher.iv = iv
    decipher.auth_tag = tag
    decipher.auth_data = ""
    decipher.update(ciphertext) + decipher.final
  end

  module_function :encrypt, :decrypt, :encrypt_for_proxy, :decrypt_for_proxy
end
