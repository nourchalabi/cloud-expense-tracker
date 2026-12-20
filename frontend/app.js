import { PublicClientApplication } from "@azure/msal-browser";

const API_URL = (import.meta.env.VITE_API_URL || "").replace(/\/+$/, "");

const msal = new PublicClientApplication({
    auth: {
        clientId: "ab24bdee-bae8-4ec0-a34d-6b2bfec5737e",
        authority: "https://login.microsoftonline.com/14ed001d-b0d4-4dcc-9446-0d74f496f1e4",
        redirectUri: window.location.origin
    },
    cache: {
        cacheLocation: "sessionStorage"
    }
});

const loginRequest = {
    scopes: [
        "api://ea0c9c5a-64fe-4f65-8cf0-28f81f6e8104/access_as_user"
    ]
};

const $ = id => document.getElementById(id);

const message = $("message");
const form = $("expenseForm");

async function getToken() {
    const request = {
        ...loginRequest,
        account: msal.getActiveAccount()
    };

    try {
        const result = await msal.acquireTokenSilent(request);
        return result.accessToken;
    } catch (error) {
        if (error.name !== "InteractionRequiredAuthError") {
            throw error;
        }

        const result = await msal.acquireTokenPopup(request);
        return result.accessToken;
    }
}

async function apiRequest(method, data) {

    if (!API_URL) {
        throw new Error("Backend API is not deployed yet.");
    }

    const token = await getToken();

    const options = {
        method,
        headers: {
            Authorization: "Bearer " + token,
            "Content-Type": "application/json"
        }
    };

    if (data) {
        options.body = JSON.stringify(data);
    }

    const response = await fetch(
        API_URL + "/expenses",
        options
    );

    const result = await response.json();

    if (!response.ok) {
        throw new Error(result.error || "API request failed.");
    }

    return result;
}

async function loadExpenses() {

    const expenses = await apiRequest("GET");

    $("expenses").replaceChildren();

    let total = 0;

    for (const expense of expenses) {

        total += Number(expense.amount);

        const row = document.createElement("div");
        row.style.padding = "12px";
        row.style.borderBottom = "1px solid #ddd";

        row.textContent =
            expense.name + " | " +
            Number(expense.amount).toFixed(2) + " TRY | " +
            expense.date + " | " +
            expense.receipt_status;

        $("expenses").appendChild(row);
    }

    if (!expenses.length) {
        $("expenses").textContent = "No expenses yet.";
    }

    $("total").textContent = total.toFixed(2) + " TRY";
}

async function showDashboard(account) {

    msal.setActiveAccount(account);

    $("loginBtn").hidden = true;
    $("logoutBtn").hidden = false;
    $("welcome").hidden = true;
    $("dashboard").hidden = false;

    $("userName").textContent =
        "Welcome, " + (account.name || account.username);

    message.textContent = "Microsoft authentication successful.";

    if (API_URL) {
        await loadExpenses();
    }
}

$("loginBtn").addEventListener("click", async () => {

    $("loginBtn").disabled = true;

    try {
        const result = await msal.loginPopup(loginRequest);
        await showDashboard(result.account);
    } catch (error) {
        message.textContent = error.message;
    } finally {
        $("loginBtn").disabled = false;
    }
});

$("logoutBtn").addEventListener("click", async () => {

    await msal.logoutRedirect({
        account: msal.getActiveAccount(),
        postLogoutRedirectUri: window.location.origin
    });
});

function readReceipt(file) {

    return new Promise((resolve, reject) => {

        const reader = new FileReader();

        reader.onload = () => resolve({
            contentType: file.type,
            base64: reader.result.split(",")[1]
        });

        reader.onerror = reject;

        reader.readAsDataURL(file);
    });
}

form.addEventListener("submit", async event => {

    event.preventDefault();

    const button = form.querySelector("button[type=submit]");
    button.disabled = true;

    try {

        const expense = {
            name: $("name").value.trim(),
            amount: $("amount").value,
            date: $("date").value
        };

        const file = $("receipt").files[0];

        if (file) {

            if (file.size > 2 * 1024 * 1024) {
                throw new Error("Maximum receipt size is 2 MB.");
            }

            expense.receipt = await readReceipt(file);
        }

        const saved = await apiRequest("POST", expense);

        window.gtag?.("event", "add_expense");

        if (file && saved.receipt_status !== "UPLOAD_FAILED") {
            window.gtag?.("event", "upload_receipt");
        }

        form.reset();

        message.textContent =
            saved.receipt_status === "UPLOAD_FAILED"
                ? "Expense saved, but receipt upload failed."
                : "Expense added successfully.";

        await loadExpenses();

    } catch (error) {
        message.textContent = error.message;
    } finally {
        button.disabled = false;
    }
});

const refreshButton = document.createElement("button");

refreshButton.textContent = "Refresh Expenses";
refreshButton.style.marginBottom = "15px";

$("expenses").before(refreshButton);

refreshButton.addEventListener("click", async () => {
    try {
        await loadExpenses();
    } catch (error) {
        message.textContent = error.message;
    }
});

async function initialize() {

    $("loginBtn").disabled = true;

    try {

        await msal.initialize();

        const account =
            msal.getActiveAccount() || msal.getAllAccounts()[0];

        if (account) {
            await showDashboard(account);
        }

    } catch (error) {
        message.textContent = error.message;
    } finally {
        $("loginBtn").disabled = false;
    }
}

initialize();
