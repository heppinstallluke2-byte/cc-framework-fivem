CC_CORE_CONFIG = {
    DatabaseResource = 'oxmysql',
    CurrencySymbol = '£',
    StartingCash = 100,
    StartingBank = 500,
    MaxAccountBalance = 1000000000,
    DefaultGroup = 'user',
    AdminSetGroupMin = 'admin',
    PermissionGroups = {
        user = { level = 1, label = 'Citizen' },
        moderator = { level = 2, label = 'Moderator' },
        admin = { level = 3, label = 'Administrator' },
        owner = { level = 4, label = 'Owner' },
        superadmin = { level = 5, label = 'Super Administrator' }
    }
}
