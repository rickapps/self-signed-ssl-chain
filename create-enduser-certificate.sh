#!/bin/bash
# Edit the four lines below to suit 
country_code="US"
state_province="Colorado"
city_town="Denver"
dept_name="SSL\/TLS"

# You will need to edit the following lines to match the paths to your files.
# End user certs can be signed by either the root or intermediate CA.
signing_key="./intermediate_key.pem"
signing_cert="./intermediate.crt"
enduser_ext="./enduser.ext"

read -p "Name of your company? " company_name
read -p "Domain name for your intranet? " domain_name
while true; do
read -p "Wildcard? Include all subdomains for this domain? (y/n) " yn
case $yn in
    [yY] ) isWildCard=true
    break;;
    [nN] ) isWildCard=false
    break;;
    * ) echo Answer y or n
esac
done
while true; do
# -s hides the password as it is typed
read -s -p "Enter the password you want to use for the new private key file: " password
echo
# verify the password
read -s -p "Enter the password again: " password2
echo
if [ "$password" == "$password2" ]; then
break
else
echo "Passwords do not match. Try again."
fi
done
# The signing key may have a different password than the new key.
read -s -p "Enter the password for the signing key ($signing_key): " signing_password
echo
# Pass the passwords to openssl through environment variables (env:...) rather than
# on the command line (pass:...), where other users could see them in the process list.
export KEY_PASSWORD="$password"
export SIGNING_PASSWORD="$signing_password"

# check for root certificate and private key files
if [ ! -f "$signing_cert" ] || [ ! -f "$signing_key" ] || [ ! -f "$enduser_ext" ]; then
    echo "Necessary support files not found. Run create-certificate-chain.sh first or alter this script."
    exit 1
fi

# Name the end user cert file and private key file.
enduser_cert=${domain_name}".crt"
enduser_key=${domain_name}".key"


# Browsers ignore the CN and only accept the hostnames listed in subjectAltName (SAN),
# so every enduser cert needs a SAN. A wildcard does not cover the bare domain, so list both.
if [ "$isWildCard" = true ]
then
echo subjectAltName=DNS:${domain_name},DNS:*.${domain_name} | cat "$enduser_ext" - > enduserTmp.ext
domain_name="*."${domain_name}
else
echo subjectAltName=DNS:${domain_name} | cat "$enduser_ext" - > enduserTmp.ext
fi

# Create a new private key for our end user cert.
# If we were renewing a root cert or an intermediate cert, we would reuse the original private key if we
# knew it was still secure. Generating a new key would break our chain and we would need to reissue all the
# end user certs that were signed by the root or intermediate cert.
openssl genrsa -aes256 -passout env:KEY_PASSWORD -out "$enduser_key" 4096

# Create a certificate signing request.
openssl req -new -key "$enduser_key" -passin env:KEY_PASSWORD -out enduser.csr -subj "/C=$country_code/ST=$state_province/L=$city_town/O=$company_name/OU=$dept_name/CN=$domain_name"
# Create the enduser cert signed by the intermediate or root cert.
openssl x509 -CA "$signing_cert" -CAkey "$signing_key" -passin env:SIGNING_PASSWORD -days 730 -req -in enduser.csr -out "$enduser_cert" -extfile enduserTmp.ext
# Remove the temporary file.
rm enduserTmp.ext
# Display the end user cert.
openssl x509 -in "$enduser_cert" -text -noout